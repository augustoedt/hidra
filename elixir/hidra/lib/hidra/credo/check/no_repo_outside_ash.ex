defmodule Hidra.Credo.Check.NoRepoOutsideAsh do
  @moduledoc """
  Implementa a regra `struct/no-repo-outside-ash`: código de negócio do app não chama o `Repo`,
  `Ecto.Query`, `Ecto.Multi` nem `Ecto.Adapters.SQL`. O acesso a dados passa por actions Ash e pela
  code interface do domain. O próprio repo (`use AshPostgres.Repo`) fica de fora.
  """

  @rule_id "struct/no-repo-outside-ash"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID011",
    base_priority: :high,
    category: :design,
    explanations: [check: Message.explanation("struct/no-repo-outside-ash")]

  alias Credo.IssueMeta
  alias Credo.SourceFile
  alias Hidra.Credo.StructFile

  @forbidden [[:Ecto, :Query], [:Ecto, :Multi], [:Ecto, :Adapters, :SQL]]

  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    source = SourceFile.source(source_file)

    if StructFile.business?(filename) and not (source =~ ~r/use\s+(AshPostgres|Ecto)\.Repo\b/) do
      source_file
      |> Credo.Code.ast()
      |> elem(1)
      |> calls()
      |> Enum.map(fn {line, trigger} -> issue(source_file, params, line, trigger) end)
    else
      []
    end
  end

  defp calls(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., meta, [{:__aliases__, _, parts}, fun]}, _, _} = node, acc when is_atom(fun) ->
          if forbidden?(parts),
            do:
              {node, [{meta[:line], Enum.map_join(parts, ".", &to_string/1) <> ".#{fun}"} | acc]},
            else: {node, acc}

        {directive, meta, [{:__aliases__, _, parts} | _]} = node, acc
        when directive in [:import, :alias] ->
          if forbidden?(parts),
            do:
              {node,
               [{meta[:line], "#{directive} " <> Enum.map_join(parts, ".", &to_string/1)} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq_by(&elem(&1, 0))
  end

  defp forbidden?(parts),
    do: List.last(parts) == :Repo or Enum.any?(@forbidden, &List.starts_with?(parts, &1))

  defp issue(source_file, params, line, trigger, extra \\ "") do
    format_issue(IssueMeta.for(source_file, params),
      message: Message.message(Rules.fetch!(@rule_id)) <> extra,
      trigger: trigger,
      line_no: line
    )
  end
end
