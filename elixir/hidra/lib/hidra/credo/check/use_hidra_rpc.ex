defmodule Hidra.Credo.Check.UseHidraRpc do
  @moduledoc """
  Implementa a regra `typescript/use-hidra-rpc`: a web chama `Hidra.Rpc.run/3` e
  `Hidra.Rpc.validate/3`, nunca `AshTypescript.Rpc.run_action` ou `validate_action` direto (que
  aceitariam o tenant mandado pelo cliente).
  """

  @rule_id "typescript/use-hidra-rpc"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID020",
    base_priority: :high,
    category: :warning,
    explanations: [check: Message.explanation("typescript/use-hidra-rpc")]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Hidra.Credo.WebFile

  @impl Credo.Check
  def run(%Credo.SourceFile{filename: filename} = source_file, params) do
    if WebFile.web?(filename) do
      issue_meta = IssueMeta.for(source_file, params)

      {_ast, lines} =
        source_file
        |> Code.ast()
        |> elem(1)
        |> Macro.prewalk([], fn
          {{:., meta, [{:__aliases__, _, [:AshTypescript, :Rpc]}, fun]}, _, _} = node, acc
          when fun in [:run_action, :validate_action] ->
            {node, [{meta[:line], "AshTypescript.Rpc.#{fun}"} | acc]}

          node, acc ->
            {node, acc}
        end)

      Enum.map(lines, fn {line, trigger} ->
        format_issue(issue_meta,
          message: Message.message(Rules.fetch!(@rule_id)),
          trigger: trigger,
          line_no: line
        )
      end)
    else
      []
    end
  end
end
