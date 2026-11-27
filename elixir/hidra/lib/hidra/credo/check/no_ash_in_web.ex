defmodule Hidra.Credo.Check.NoAshInWeb do
  @moduledoc """
  Implementa a regra `ash/no-ash-in-web`: arquivos da web não chamam `Ash`, `Ash.Query`,
  `Ash.Changeset` nem `Ash.ActionInput`. Aliases (`alias Ash.Query`, `alias Ash.Query, as: Q`,
  `alias Ash.{Query, Changeset}`) são resolvidos.

  Continuam permitidos na web: `AshPhoenix.*`, structs de erro (`%Ash.Error.Forbidden{}`) e
  introspecção (`Ash.Resource.Info`).
  """

  @rule_id "ash/no-ash-in-web"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID001",
    base_priority: :high,
    category: :design,
    explanations: [check: Message.explanation("ash/no-ash-in-web")]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Hidra.Credo.WebFile

  @forbidden [[:Ash], [:Ash, :Query], [:Ash, :Changeset], [:Ash, :ActionInput]]

  @impl Credo.Check
  def run(%Credo.SourceFile{filename: filename} = source_file, params) do
    if WebFile.web?(filename) do
      issue_meta = IssueMeta.for(source_file, params)
      ast = Code.ast(source_file) |> elem(1)
      aliases = collect_aliases(ast)

      ast
      |> calls(aliases)
      |> Enum.map(fn {line, trigger} -> issue(issue_meta, line, trigger) end)
    else
      []
    end
  end

  defp collect_aliases(ast) do
    {_ast, aliases} = Macro.prewalk(ast, %{}, &collect_alias/2)
    aliases
  end

  defp collect_alias({:alias, _meta, [{:__aliases__, _, parts}]} = node, acc) do
    {node, Map.put(acc, List.last(parts), parts)}
  end

  defp collect_alias(
         {:alias, _meta, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [as]}]]} = node,
         acc
       ) do
    {node, Map.put(acc, as, parts)}
  end

  defp collect_alias(
         {:alias, _meta, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]} = node,
         acc
       ) do
    acc =
      Enum.reduce(children, acc, fn
        {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
        _other, acc -> acc
      end)

    {node, acc}
  end

  defp collect_alias(node, acc), do: {node, acc}

  defp calls(ast, aliases) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, [head | rest]}, fun]}, meta, _args} = node, acc
        when is_atom(fun) and fun != :{} ->
          module = Map.get(aliases, head, [head]) ++ rest

          if module in @forbidden do
            {node, [{meta[:line], Enum.join(module, ".") <> "." <> Atom.to_string(fun)} | acc]}
          else
            {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq()
  end

  defp issue(issue_meta, line, trigger) do
    format_issue(issue_meta,
      message: Message.message(Rules.fetch!(@rule_id)),
      trigger: trigger,
      line_no: line
    )
  end
end
