defmodule Hidra.Credo.Check.KnownModuleKind do
  @moduledoc """
  Implementa a regra `struct/known-module-kind`: todo módulo de negócio do app é de um tipo que o
  Ash conhece (domain, resource, tipo, change, validation, preparation, calculation, check,
  reactor, extensão Spark) ou infraestrutura comum (repo, `Application`, mailer, worker do Oban, contador do Hammer).
  Um módulo comum (um "service") só com ADR citado no `@moduledoc`. A raiz do app (`lib/<app>.ex`)
  fica de fora.
  """

  @rule_id "struct/known-module-kind"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID012",
    base_priority: :high,
    category: :design,
    explanations: [check: Message.explanation("struct/known-module-kind")]

  alias Credo.IssueMeta
  alias Credo.SourceFile
  alias Hidra.Credo.StructFile

  @known ~r/^\s*(use\s+(Ash\w*|Hidra\w*|Spark|Reactor|Application|Swoosh\.Mailer|Oban\.Worker|Gettext|Hammer)\b|@behaviour\s+Ash|defimpl\s+Ash)/m

  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    source = SourceFile.source(source_file)

    cond do
      not StructFile.business?(filename) ->
        []

      not (source =~ ~r/defmodule\s/) ->
        []

      Regex.match?(@known, source) ->
        []

      Regex.match?(~r/@moduledoc[^\n]*(\n[^@]*)?ADR[- ]?\d+/, source) ->
        []

      true ->
        [
          issue(
            source_file,
            params,
            StructFile.line(source, ~r/defmodule\s/),
            StructFile.module(source) || "defmodule"
          )
        ]
    end
  end

  defp issue(source_file, params, line, trigger, extra \\ "") do
    format_issue(IssueMeta.for(source_file, params),
      message: Message.message(Rules.fetch!(@rule_id)) <> extra,
      trigger: trigger,
      line_no: line
    )
  end
end
