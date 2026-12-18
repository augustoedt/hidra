defmodule Hidra.Credo.Check.NoSystemActorInWeb do
  @moduledoc """
  Implementa a regra `ash/no-system-actor-in-web`: arquivos da web não chamam o ator de sistema
  (`Hidra.Access.system_actor/0`, `Hidra.Actor.system/0`, também por alias, resolvido para o
  módulo completo: `MeuApp.Actor.system/0` não é o do Hidra). Na web ele vale o
  mesmo que `authorize?: false` (ADR 0016: é para seed, jobs e a carga da sessão).
  """

  @rule_id "ash/no-system-actor-in-web"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID004",
    base_priority: :high,
    category: :warning,
    explanations: [check: Message.explanation("ash/no-system-actor-in-web")]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Hidra.Credo.{Aliases, WebFile}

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
    aliases = Aliases.collect(ast)

    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., _, [{:__aliases__, _, parts}, fun]}, meta, _args} = node, acc ->
          if system_actor?(Aliases.expand(parts, aliases), fun) and meta[:line],
            do: {node, [meta[:line] | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq()
  end

  defp system_actor?([:Hidra, :Access], :system_actor), do: true
  defp system_actor?([:Hidra, :Actor], :system), do: true
  defp system_actor?(_module, _fun), do: false

  defp issue(issue_meta, line) do
    format_issue(issue_meta,
      message: Message.message(Rules.fetch!(@rule_id)),
      trigger: "system_actor",
      line_no: line
    )
  end
end
