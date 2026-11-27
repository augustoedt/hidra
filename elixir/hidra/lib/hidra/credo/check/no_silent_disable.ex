defmodule Hidra.Credo.Check.NoSilentDisable do
  @moduledoc """
  Implementa a regra `docs/no-silent-disable`: todo comentário `credo:disable-*` cita um ADR
  (`ADR-NNNN`) na mesma linha.

  Vale para `lib/` e `test/`. O `mix hidra.check` também roda esta regra fora do Credo, porque um
  `# credo:disable-for-this-file` sem lista de checks esconderia o próprio achado.
  """

  @rule_id "docs/no-silent-disable"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID003",
    base_priority: :high,
    category: :readability,
    explanations: [check: Message.explanation("docs/no-silent-disable")]

  alias Credo.IssueMeta

  @disable ~r/^#\s*credo:disable-for-(this-file|next-line|previous-line|lines)/
  @adr ~r/\bADR-\d{4}\b/

  @impl Credo.Check
  def run(%Credo.SourceFile{} = source_file, params) do
    issue_meta = IssueMeta.for(source_file, params)

    source_file
    |> Credo.SourceFile.source()
    |> scan()
    |> Enum.map(fn {line, trigger} ->
      format_issue(issue_meta,
        message: Message.message(Rules.fetch!(@rule_id)),
        trigger: trigger,
        line_no: line
      )
    end)
  end

  @doc """
  Comentários `credo:disable-*` sem ADR, como `{linha, comentário}`. Lê só comentários de
  verdade (via `Code.string_to_quoted_with_comments/2`), então texto dentro de strings e
  heredocs não conta. Usada também pelo `mix hidra.check`, que roda a regra sem passar pelo Credo.
  """
  @spec scan(String.t()) :: [{pos_integer(), String.t()}]
  def scan(source) when is_binary(source) do
    source
    |> comments()
    |> Enum.filter(fn {_line, text} ->
      Regex.match?(@disable, text) and not Regex.match?(@adr, text)
    end)
  end

  defp comments(source) do
    case Code.string_to_quoted_with_comments(source, emit_warnings: false) do
      {:ok, _ast, comments} -> Enum.map(comments, &{&1.line, String.trim(&1.text)})
      {:error, _} -> raw_comments(source)
    end
  end

  # Arquivo que não compila: cai para a leitura por linha, pegando do `#` em diante.
  defp raw_comments(source) do
    source
    |> String.split("\n")
    |> Enum.with_index(1)
    |> Enum.flat_map(fn {text, line} ->
      case String.split(text, "#", parts: 2) do
        [_code, comment] -> [{line, "#" <> String.trim(comment)}]
        [_] -> []
      end
    end)
  end
end
