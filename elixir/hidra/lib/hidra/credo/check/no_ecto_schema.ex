defmodule Hidra.Credo.Check.NoEctoSchema do
  @moduledoc """
  Implementa a regra `struct/no-ecto-schema`: código do app não define schema Ecto
  (`use Ecto.Schema`). Dado do app é resource Ash, criado pelo `mix hidra.gen.resource`.
  """

  @rule_id "struct/no-ecto-schema"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID010",
    base_priority: :high,
    category: :design,
    explanations: [check: Message.explanation("struct/no-ecto-schema")]

  alias Credo.IssueMeta
  alias Credo.SourceFile
  alias Hidra.Credo.StructFile

  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    if StructFile.business?(filename) do
      {_ast, lines} =
        source_file
        |> Credo.Code.ast()
        |> elem(1)
        |> Macro.prewalk([], fn
          {:use, meta, [{:__aliases__, _, [:Ecto, :Schema]} | _]} = node, acc ->
            {node, [meta[:line] | acc]}

          node, acc ->
            {node, acc}
        end)

      Enum.map(lines, &issue(source_file, params, &1, "use Ecto.Schema"))
    else
      []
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
