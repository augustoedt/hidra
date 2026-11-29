defmodule Mix.Tasks.Hidra.Tidy do
  @shortdoc "Ajusta o código gerado por terceiros para passar no Credo estrito"

  @moduledoc """
  Ajusta o código que o Phoenix, o Ash e o AshAuthentication geram, para o projeto novo passar no
  `mix credo --strict` sem relaxar o `.credo.exs`. O `mix hidra.new` chama esta task.

      mix hidra.tidy

  Lê os achados do Credo (JSON) e corrige só estes tipos, que têm correção mecânica:

    * `ModuleDoc`: acrescenta um `@moduledoc` curto (pelo tipo do módulo: domain, resource,
      router JSON:API, segredos, textos de login);
    * `TagTODO` num comentário `# TODO: ...`: vira `# Pendente: ...` (o `hidra.new` registra a
      pendência no checkpoint do projeto);
    * `AliasUsage`: acrescenta o `alias` no topo do módulo e encurta as chamadas;
    * `AliasOrder`: ordena o bloco de aliases.

  Repete até não sobrar achado desses tipos (no máximo três passadas) e roda `mix format`.
  Termina com uma linha JSON: `{"ok":true,"fixed":N,"remaining":[...]}`; `remaining` são os achados
  que pedem decisão.
  """

  use Mix.Task

  @fixable ~w(ModuleDoc TagTODO AliasUsage AliasOrder)

  @impl Mix.Task
  def run(_argv) do
    {fixed, remaining} = loop(0, 3)
    Mix.shell().info(Jason.encode!(%{ok: remaining == [], fixed: fixed, remaining: remaining}))

    # Achado que pede decisão: sai com 1 para quem chamou (o `hidra.new`) parar e mostrar.
    if remaining != [], do: exit({:shutdown, 1})
  end

  defp loop(fixed, 0), do: {fixed, credo() |> Enum.map(&describe/1)}

  defp loop(fixed, rounds) do
    issues = credo()
    {fixable, other} = Enum.split_with(issues, &(check(&1) in @fixable))

    if fixable == [] do
      {fixed, Enum.map(other, &describe/1)}
    else
      fixable
      |> Enum.group_by(& &1["filename"])
      |> Enum.each(fn {file, list} -> fix_file(file, list) end)

      {_out, _} = System.cmd("mix", ["format"], stderr_to_stdout: true)
      loop(fixed + length(fixable), rounds - 1)
    end
  end

  defp credo do
    {out, _status} =
      System.cmd("mix", ["credo", "--strict", "--format", "json"], stderr_to_stdout: true)

    with [_ | _] = parts <- String.split(out, ~r/^\{/m, parts: 2),
         {:ok, %{"issues" => issues}} <- Jason.decode("{" <> List.last(parts)) do
      issues
    else
      _ -> []
    end
  end

  defp check(issue), do: issue["check"] |> String.split(".") |> List.last()

  defp describe(issue),
    do: "#{issue["filename"]}:#{issue["line_no"]} #{check(issue)} #{issue["message"]}"

  # Correções de baixo para cima, para os números de linha seguirem válidos.
  defp fix_file(file, issues) do
    lines = file |> File.read!() |> String.split("\n")

    lines =
      issues
      |> Enum.sort_by(& &1["line_no"], :desc)
      |> Enum.reduce(lines, fn issue, lines -> fix(check(issue), issue, lines) end)

    File.write!(file, Enum.join(lines, "\n"))
  end

  defp fix("ModuleDoc", %{"trigger" => module}, lines) do
    source = Enum.join(lines, "\n")

    case Enum.find_index(lines, &(&1 =~ ~r/^\s*defmodule #{Regex.escape(module)} do\s*$/)) do
      nil -> lines
      index -> List.insert_at(lines, index + 1, ~s(  @moduledoc "#{moduledoc(module, source)}"\n))
    end
  end

  defp fix("TagTODO", %{"line_no" => line}, lines) do
    List.update_at(
      lines,
      line - 1,
      &Regex.replace(~r/#\s*TODO:?\s*/, &1, "# Pendente: ", global: false)
    )
  end

  defp fix("AliasUsage", %{"trigger" => module}, lines) do
    short = module |> String.split(".") |> List.last()
    shortened = Enum.map(lines, &String.replace(&1, module <> ".", short <> "."))

    if Enum.any?(shortened, &(&1 =~ ~r/^\s*alias #{Regex.escape(module)}\s*$/)),
      do: shortened,
      else:
        shortened
        |> List.insert_at(top_index(shortened), "  alias #{module}")
        |> sort_aliases(top_index(shortened))
  end

  defp fix("AliasOrder", %{"line_no" => line}, lines), do: sort_aliases(lines, line - 1)
  defp fix(_check, _issue, lines), do: lines

  # Depois do último `use`/`import`/`alias`/`require` do topo do módulo (dois espaços), ou do
  # `@moduledoc`, ou do `defmodule`.
  defp top_index(lines) do
    start = Enum.find_index(lines, &String.starts_with?(&1, "defmodule ")) || 0

    first_def =
      Enum.find_index(
        lines,
        &(&1 =~ ~r/^  (def|defp|defmacro|@doc|@spec|@impl|on_mount|attr|slot)\b/)
      ) || length(lines)

    lines
    |> Enum.with_index()
    |> Enum.filter(fn {line, index} ->
      index > start and index < first_def and line =~ ~r/^  (use|import|alias|require) /
    end)
    |> List.last()
    |> case do
      {_line, index} -> index + 1
      nil -> moduledoc_end(lines, start) + 1
    end
  end

  defp moduledoc_end(lines, start) do
    case Enum.find_index(lines, &String.starts_with?(&1, "  @moduledoc")) do
      nil ->
        start

      index ->
        if String.ends_with?(Enum.at(lines, index), ~s(""")) do
          Enum.find_index(Enum.drop(lines, index + 1), &(String.trim(&1) == ~s("""))) + index + 1
        else
          index
        end
    end
  end

  # Ordena o bloco contíguo de `alias` (mesma indentação) que contém a linha.
  defp sort_aliases(lines, index) do
    alias? = &(&1 =~ ~r/^\s*alias [A-Z][\w.]*\s*$/)

    if alias?.(Enum.at(lines, index) || "") do
      first =
        index
        |> Stream.iterate(&(&1 - 1))
        |> Enum.find(&(&1 < 0 or not alias?.(Enum.at(lines, &1))))
        |> Kernel.+(1)

      last =
        index
        |> Stream.iterate(&(&1 + 1))
        |> Enum.find(&(&1 >= length(lines) or not alias?.(Enum.at(lines, &1))))
        |> Kernel.-(1)

      block = lines |> Enum.slice(first..last) |> Enum.sort_by(&String.trim/1)
      Enum.slice(lines, 0, first) ++ block ++ Enum.drop(lines, last + 1)
    else
      lines
    end
  end

  defp moduledoc(module, source) do
    name = module |> String.split(".") |> List.last()

    cond do
      source =~ "use Ash.Domain" ->
        "Domain #{name}: resources e code interface."

      source =~ ~r/use (Ash|Hidra)\.Resource/ ->
        "Resource #{name}."

      source =~ "use AshJsonApi.Router" ->
        "Rotas JSON:API dos domains."

      source =~ "use AshAuthentication.Secret" ->
        "Segredos da autenticação, lidos da configuração."

      source =~ "AshAuthentication.Phoenix.Overrides" ->
        "Textos e estilos das telas de login."

      true ->
        "#{name}."
    end
  end
end
