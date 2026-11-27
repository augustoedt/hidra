defmodule Hidra.Credo.Check.NoAuthorizeFalseInWeb do
  @moduledoc """
  Implementa a regra `ash/no-authorize-false-in-web`: arquivos da web não passam
  `authorize?: false`, nem em keyword list (`get!(id, authorize?: false)`) nem como argumentos
  soltos (`Keyword.put(opts, :authorize?, false)`).
  """

  @rule_id "ash/no-authorize-false-in-web"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID002",
    base_priority: :high,
    category: :warning,
    explanations: [check: Message.explanation("ash/no-authorize-false-in-web")]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Hidra.Credo.WebFile

  @impl Credo.Check
  def run(%Credo.SourceFile{filename: filename} = source_file, params) do
    if WebFile.web?(filename) do
      issue_meta = IssueMeta.for(source_file, params)

      source_file
      |> Code.ast()
      |> elem(1)
      |> lines()
      |> Enum.map(&issue(issue_meta, &1))
    else
      []
    end
  end

  defp lines(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {_call, meta, args} = node, acc when is_list(args) ->
          if Keyword.has_key?(meta, :line) and authorize_false?(args) do
            {node, [meta[:line] | acc]}
          else
            {node, acc}
          end

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq()
  end

  defp authorize_false?(args) do
    loose_pair?(args) or Enum.any?(args, &literal_pair?/1)
  end

  defp loose_pair?([:authorize?, false | _rest]), do: true
  defp loose_pair?([_ | rest]), do: loose_pair?(rest)
  defp loose_pair?([]), do: false

  defp literal_pair?({:authorize?, false}), do: true
  defp literal_pair?(list) when is_list(list), do: Enum.any?(list, &literal_pair?/1)
  defp literal_pair?({key, value}) when is_atom(key), do: literal_pair?(value)
  defp literal_pair?(_other), do: false

  defp issue(issue_meta, line) do
    format_issue(issue_meta,
      message: Message.message(Rules.fetch!(@rule_id)),
      trigger: "authorize?: false",
      line_no: line
    )
  end
end
