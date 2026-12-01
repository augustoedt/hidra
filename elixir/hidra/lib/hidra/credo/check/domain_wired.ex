defmodule Hidra.Credo.Check.DomainWired do
  @moduledoc """
  Implementa a regra `struct/domain-wired`: todo domain do app está em `:ash_domains` no
  `config/config.exs` e, com Boundary, nas `exports` da raiz do app (`lib/<app>.ex`). O
  `mix hidra.gen.domain` faz as duas coisas.
  """

  @rule_id "struct/domain-wired"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID014",
    base_priority: :high,
    category: :design,
    explanations: [check: Message.explanation("struct/domain-wired")]

  alias Credo.IssueMeta
  alias Credo.SourceFile
  alias Hidra.Credo.StructFile

  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    source = SourceFile.source(source_file)

    with true <- StructFile.business?(filename),
         true <- source =~ ~r/use\s+Ash\.Domain\b/,
         module when is_binary(module) <- StructFile.module(source),
         [_ | _] = missing <- missing(StructFile.root(filename), module) do
      [
        issue(
          source_file,
          params,
          StructFile.line(source, ~r/defmodule\s/),
          module,
          " Falta: #{Enum.join(missing, " e ")}."
        )
      ]
    else
      _ -> []
    end
  end

  defp missing(root, module) do
    config = read(Path.join(root, "config/config.exs"))
    [app | rest] = String.split(module, ".")
    boundary = read(Path.join(root, "lib/#{Macro.underscore(app)}.ex"))

    [
      {config != "" and not (config =~ ~r/ash_domains:[^\]]*\b#{Regex.escape(module)}\b/),
       ":ash_domains"},
      {boundary =~ "use Boundary" and boundary =~ "exports:" and
         not (boundary =~ ~r/exports:[^\]]*\b#{Regex.escape(Enum.join(rest, "."))}\b/),
       "exports do Boundary"}
    ]
    |> Enum.filter(&elem(&1, 0))
    |> Enum.map(&elem(&1, 1))
  end

  defp read(path), do: if(File.regular?(path), do: File.read!(path), else: "")

  defp issue(source_file, params, line, trigger, extra) do
    format_issue(IssueMeta.for(source_file, params),
      message: Message.message(Rules.fetch!(@rule_id)) <> extra,
      trigger: trigger,
      line_no: line
    )
  end
end
