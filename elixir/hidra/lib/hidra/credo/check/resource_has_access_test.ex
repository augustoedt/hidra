defmodule Hidra.Credo.Check.ResourceHasAccessTest do
  @moduledoc """
  Implementa a regra `struct/resource-has-access-test`: todo resource do app aparece em algum teste
  (o gerador cria o teste de acesso no caminho espelhado: `test/<app>/<dominio>/<x>_test.exs`).
  Resources embutidos e o token do AshAuthentication ficam de fora.
  """

  @rule_id "struct/resource-has-access-test"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID013",
    base_priority: :high,
    category: :design,
    explanations: [check: Message.explanation("struct/resource-has-access-test")]

  alias Credo.IssueMeta
  alias Credo.SourceFile
  alias Hidra.Credo.StructFile

  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    source = SourceFile.source(source_file)
    module = StructFile.module(source)

    cond do
      not StructFile.business?(filename) or not StructFile.resource?(source) or is_nil(module) ->
        []

      source =~ ~r/data_layer:\s*:embedded/ or source =~ "AshAuthentication.TokenResource" ->
        []

      tested?(StructFile.root(filename), module) ->
        []

      true ->
        [
          issue(
            source_file,
            params,
            StructFile.line(source, ~r/defmodule\s/),
            module,
            " Teste esperado: #{StructFile.test_path(filename)}."
          )
        ]
    end
  end

  # Algum arquivo de teste cita o módulo pelo nome completo.
  defp tested?(root, module) do
    root
    |> Path.join("test/**/*.exs")
    |> Path.wildcard()
    |> Enum.any?(&(File.read!(&1) =~ module))
  end

  defp issue(source_file, params, line, trigger, extra) do
    format_issue(IssueMeta.for(source_file, params),
      message: Message.message(Rules.fetch!(@rule_id)) <> extra,
      trigger: trigger,
      line_no: line
    )
  end
end
