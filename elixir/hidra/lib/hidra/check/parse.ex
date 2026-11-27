defmodule Hidra.Check.Parse do
  @moduledoc """
  Converte a saída das ferramentas (`mix format`, `mix compile`, `mix credo`, `mix test`) em
  achados. Quando a saída não tem arquivo e linha reconhecíveis, devolve um achado só, com o
  final da saída em `detail`.
  """

  alias Hidra.Finding

  @detail_lines 40

  @doc """
  Arquivos não formatados na saída de `mix format --check-formatted`. Aceita a lista
  `* arquivo` e o formato do Elixir 1.18 (caminho absoluto seguido do diff). Os caminhos
  voltam relativos a `root`.
  """
  @spec format(String.t(), String.t()) :: [Finding.t()]
  def format(output, root \\ File.cwd!()) do
    files =
      output
      |> strip_ansi()
      |> then(
        &Regex.scan(~r/^(?:\s+\*\s+)?(\S+\.(?:ex|exs|heex))\s*$/m, &1, capture: :all_but_first)
      )
      |> List.flatten()
      |> Enum.map(&Path.relative_to(&1, root))
      |> Enum.uniq()

    case files do
      [] -> [Finding.from_rule("check/format", detail: tail(output))]
      files -> Enum.map(files, &Finding.from_rule("check/format", file: &1))
    end
  end

  @doc """
  Avisos e erros de `mix compile`. Cada aviso vira um achado com arquivo e linha:

  - avisos do Elixir 1.18 (`warning: …` seguido de `└─ arquivo:linha`);
  - erros de verifier do Hidra, que trazem `[regra]` no texto e viram achados daquela regra;
  - avisos do Boundary (`forbidden reference to …` seguido de `arquivo:linha`), que viram
    `boundary/forbidden-reference`;
  - erros de compilação (`** (CompileError) arquivo:linha: …`).
  """
  @spec compile(String.t()) :: [Finding.t()]
  def compile(output) do
    findings =
      output
      |> strip_ansi()
      |> blocks()
      |> Enum.flat_map(&compile_block/1)
      |> Enum.uniq()

    case findings do
      [] -> [Finding.from_rule("check/compile", detail: tail(output))]
      findings -> findings
    end
  end

  # Um bloco começa numa linha `warning:`/`error:` ou `** (XError)` e vai até o próximo.
  defp blocks(text) do
    text
    |> String.split("\n")
    |> Enum.chunk_while(
      [],
      fn line, acc ->
        if block_start?(line) and acc != [],
          do: {:cont, Enum.reverse(acc), [line]},
          else: {:cont, [line | acc]}
      end,
      fn acc -> {:cont, Enum.reverse(acc), []} end
    )
    |> Enum.filter(&block_start?(List.first(&1, "")))
  end

  defp block_start?(line),
    do: Regex.match?(~r/^\s*(?:warning|error): |^\s*\*\* \(\w+Error\) /, line)

  defp compile_block([first | _] = lines) do
    text = Enum.join(lines, "\n")

    case location(lines) do
      nil ->
        []

      {file, line} ->
        [block_finding(text, first, file, line)]
    end
  end

  defp location(lines) do
    Enum.find_value(lines, fn line ->
      cond do
        match = Regex.run(~r/└─ ([^:\s]+):(\d+)/, line) ->
          location_from(match)

        match = Regex.run(~r/^\s+([\w\/.-]+\.(?:ex|exs|heex)):(\d+)\s*$/, line) ->
          location_from(match)

        match = Regex.run(~r/\*\* \(\w+Error\) ([^:\s]+):(\d+)/, line) ->
          location_from(match)

        true ->
          nil
      end
    end)
  end

  defp location_from([_, file, line]), do: {file, String.to_integer(line)}

  defp block_finding(text, first, file, line) do
    opts = [file: file, line: line]

    cond do
      match = Regex.run(~r/\[([a-z]+\/[a-z0-9-]+)\] (.+)$/m, text) ->
        [_, id, rest] = match
        rule_finding(id, rest, opts, first)

      match = Regex.run(~r/forbidden reference to (\S+)\s*\n\s*\(([^)]+)\)/, text) ->
        [_, module, why] = match

        Finding.from_rule(
          "boundary/forbidden-reference",
          opts ++ [message: "Referência proibida a #{module} (#{why})."]
        )

      true ->
        Finding.from_rule("check/compile", opts ++ [message: "Compilação: " <> message(first)])
    end
  end

  # O texto do verifier é "<detalhe>: <mensagem da regra> Por quê: …"; o detalhe é o que vem
  # antes da mensagem do catálogo.
  defp rule_finding(id, rest, opts, first) do
    case Hidra.Rules.fetch(id) do
      {:ok, rule} ->
        [detail | _] = String.split(rest, ": " <> rule.message, parts: 2)
        Finding.from_rule(id, opts ++ [message: "#{detail}: #{rule.message}"])

      :error ->
        Finding.from_rule("check/compile", opts ++ [message: message(first)])
    end
  end

  defp message(first) do
    first
    |> String.replace(~r/^\s*(?:warning|error): /, "")
    |> String.replace(~r/^\s*\*\* \(\w+Error\) [^:\s]+:\d+(?::\d+)?: /, "")
    |> String.trim()
  end

  @doc """
  Saída JSON de `mix credo --format json`. Achados de checks do Hidra (mensagem começando com
  `[id]`) recebem o texto do catálogo; os do Credo viram `credo/<Check>`.
  """
  @spec credo(String.t()) :: {:ok, [Finding.t()]} | {:error, String.t()}
  def credo(output) do
    with {start, _} <- :binary.match(output, "{\n"),
         json = binary_part(output, start, byte_size(output) - start),
         {:ok, %{"issues" => issues}} <- decode(json) do
      {:ok, Enum.map(issues, &credo_issue/1)}
    else
      _ -> {:error, tail(output)}
    end
  end

  defp decode(json) do
    {:ok, JSON.decode!(json)}
  rescue
    _ -> :error
  end

  defp credo_issue(%{"message" => message} = issue) do
    opts = [file: issue["filename"], line: issue["line_no"]]

    case Regex.run(~r/^\[([a-z]+\/[a-z0-9-]+)\]/, message) do
      [_, id] ->
        case Hidra.Rules.fetch(id) do
          {:ok, _rule} -> Finding.from_rule(id, opts)
          :error -> native_credo(issue, opts)
        end

      nil ->
        native_credo(issue, opts)
    end
  end

  defp native_credo(issue, opts) do
    check = issue["check"] |> to_string() |> String.replace_prefix("Elixir.", "")
    short = check |> String.split(".") |> List.last()
    location = "#{opts[:file]}:#{opts[:line]}"

    %Finding{
      rule: "credo/" <> short,
      file: opts[:file],
      line: opts[:line],
      message: issue["message"],
      why: "Regra do Credo (#{check}) ligada no `.credo.exs` do projeto.",
      fix: "Leia `mix credo explain #{location}` e corrija o código.",
      doc: "mix credo explain " <> location
    }
  end

  @doc "Falhas de `mix test`, pelo `arquivo:linha` que o ExUnit imprime em cada uma."
  @spec test(String.t()) :: [Finding.t()]
  def test(output) do
    failures =
      Regex.scan(~r/^\s+\d+\) (test .+?)\n\s+(test\/\S+?):(\d+)\s*$/m, strip_ansi(output),
        capture: :all_but_first
      )

    case failures do
      [] ->
        [Finding.from_rule("check/test", detail: tail(output))]

      failures ->
        Enum.map(failures, fn [name, file, line] ->
          Finding.from_rule("check/test",
            file: file,
            line: String.to_integer(line),
            message: "Teste falhando: " <> String.trim(name)
          )
        end)
    end
  end

  @doc "Remove as sequências de cor ANSI de uma saída."
  @spec strip_ansi(String.t()) :: String.t()
  def strip_ansi(output), do: String.replace(output, ~r/\e\[[0-9;]*m/, "")

  @doc "Últimas linhas de uma saída, para `detail`, sem cores ANSI."
  @spec tail(String.t()) :: String.t()
  def tail(output) do
    output
    |> strip_ansi()
    |> String.trim()
    |> String.split("\n")
    |> Enum.take(-@detail_lines)
    |> Enum.join("\n")
  end
end
