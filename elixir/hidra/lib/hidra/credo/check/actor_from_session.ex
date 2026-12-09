defmodule Hidra.Credo.Check.ActorFromSession do
  @moduledoc """
  Implementa a regra `ash/actor-from-session`: nos arquivos da web, `actor:` não é montado na hora
  (mapa ou struct literal) nem derivado do que o cliente manda (`params`, `payload`), seja em
  keyword list (`actor: ...`) ou por `Keyword.put/3` e `Keyword.put_new/3`. O ator vem da
  sessão: as assigns do socket ou da conexão, ou o `scope:`.

  É uma heurística, como a `tenant/no-tenant-from-params`: um ator montado antes numa variável de
  outro nome não é visto. Variáveis e chamadas de função passam.
  """

  @rule_id "ash/actor-from-session"

  # Nomes dos parâmetros por onde o cliente manda dados (controller, LiveView e Channel).
  @client_vars [:params, :payload, :unsigned_params]

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID005",
    base_priority: :high,
    category: :warning,
    explanations: [check: Message.explanation("ash/actor-from-session")]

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
        {{:., _, [{:__aliases__, _, [:Keyword]}, fun]}, meta, [_opts, :actor, value]} = node, acc
        when fun in [:put, :put_new] ->
          if meta[:line] && from_client?(value),
            do: {node, [meta[:line] | acc]},
            else: {node, acc}

        {_call, meta, args} = node, acc when is_list(args) ->
          if meta[:line] && Enum.any?(args, &client_actor?/1),
            do: {node, [meta[:line] | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq()
  end

  # `actor: valor` aparece como par numa keyword list passada à chamada.
  defp client_actor?(list) when is_list(list),
    do:
      Enum.any?(
        list,
        &(match?({:actor, value} when value != nil, &1) and from_client?(elem(&1, 1)))
      )

  defp client_actor?(_arg), do: false

  defp from_client?({:%{}, _, _}), do: true
  defp from_client?({:%, _, _}), do: true

  defp from_client?(value) do
    {_ast, found?} =
      Macro.prewalk(value, false, fn
        {name, _, context} = node, _acc when name in @client_vars and is_atom(context) ->
          {node, true}

        node, acc ->
          {node, acc}
      end)

    found?
  end

  defp issue(issue_meta, line) do
    format_issue(issue_meta,
      message: Message.message(Rules.fetch!(@rule_id)),
      trigger: "actor:",
      line_no: line
    )
  end
end
