defmodule Hidra.Credo.Check.ChannelRevalidates do
  @moduledoc """
  Implementa a regra `accounts/channel-revalidates` (com o módulo `accounts` ligado): num Channel
  da web (`use Phoenix.Channel` ou `use MeuAppWeb, :channel`), todo `handle_in/3` chama
  `Hidra.Account.SocketSession.revalidate/1`, direto ou por uma função do próprio módulo que a
  chame. Sem isso, o comando roda com o ator guardado na conexão, mesmo depois de logout, token
  vencido, conta suspensa ou papel trocado.

  Como a análise funciona:

    * cada `defmodule` é analisado sozinho (funções e aliases de outro módulo do arquivo não
      contam); módulo interno é analisado como módulo próprio;
    * funções são identificadas por nome e aridade, e uma função só conta como "revalida" se todas
      as cláusulas dela revalidam;
    * o corpo inclui `rescue`, `catch`, `else` e `after` da definição; pipes contam como chamada
      com o argumento à esquerda (`socket |> SocketSession.revalidate()`);
    * aliases valem no escopo e na ordem: os do módulo a partir de onde foram declarados, os
      herdados pelo módulo interno (só os declarados antes dele) e os da própria função; um alias
      pode usar outro já declarado;
    * argumentos com valor padrão contam para todas as aridades que criam.

  Limites (é uma heurística sobre o AST, não análise de fluxo): a regra confere que a chamada
  existe no `handle_in` ou numa função do módulo que ele chama. Não confere que ela vem antes da
  operação, que o retorno é respeitado nem que todos os caminhos passam por ela, e não segue
  chamadas a outros módulos. A garantia continua sendo do código do Channel.
  """

  @rule_id "accounts/channel-revalidates"
  @socket_session [:Hidra, :Account, :SocketSession]

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID030",
    base_priority: :high,
    category: :warning,
    param_defaults: [modules: nil],
    explanations: [
      check: Message.explanation("accounts/channel-revalidates"),
      params: [modules: "Módulos do Hidra ligados (padrão: lidos do `config/config.exs`)."]
    ]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Hidra.Credo.{Aliases, WebFile}

  @impl Credo.Check
  def run(%Credo.SourceFile{filename: filename} = source_file, params) do
    channels =
      if WebFile.web?(filename) do
        source_file
        |> Code.ast()
        |> elem(1)
        |> unpipe()
        |> modules()
        |> Enum.filter(& &1.channel?)
      else
        []
      end

    # A configuração do projeto só é lida quando o arquivo tem um Channel.
    if channels != [] and accounts?(params) do
      issue_meta = IssueMeta.for(source_file, params)

      channels
      |> Enum.flat_map(&unchecked_handle_in/1)
      |> Enum.sort()
      |> Enum.map(&issue(issue_meta, &1))
    else
      []
    end
  end

  defp accounts?(params) do
    modules = Params.get(params, :modules, __MODULE__) || Hidra.Modules.enabled(File.cwd!())
    :accounts in modules
  end

  # `a |> f(b)` vira `f(a, b)`, para a aridade da chamada ser a de verdade.
  defp unpipe(ast) do
    Macro.prewalk(ast, fn
      {:|>, _, [left, right]} = node -> pipe(left, right, node)
      node -> node
    end)
  end

  # Pipe para algo que não é chamada (`x |> (&f/1).()`) fica como está.
  defp pipe(left, right, node) do
    Macro.pipe(left, right, 0)
  rescue
    ArgumentError -> node
  end

  # Cada `defmodule` do arquivo: se é Channel e as cláusulas de `def`/`defp` do próprio corpo, cada
  # uma com os aliases em vigor onde foi escrita. As instruções são lidas em ordem: um `alias`
  # vale do ponto em que aparece em diante, e um módulo interno herda só os já declarados.
  defp modules(ast), do: modules(ast, %{})

  defp modules({:defmodule, _, [_name, [do: body]]}, outer) do
    {clauses, nested, channel?, _aliases} =
      body
      |> statements()
      |> Enum.reduce({[], [], false, outer}, fn statement, {clauses, nested, channel?, aliases} ->
        {
          clauses ++ clause(statement, aliases),
          nested ++ modules(statement, aliases),
          channel? or channel_use?(statement),
          Aliases.add(aliases, statement)
        }
      end)

    [%{clauses: clauses, channel?: channel?} | nested]
  end

  defp modules({:__block__, _, statements}, outer),
    do: Enum.flat_map(statements, &modules(&1, outer))

  defp modules(_node, _outer), do: []

  defp statements({:__block__, _, statements}), do: statements
  defp statements(statement), do: [statement]

  defp channel_use?({:use, _, [{:__aliases__, _, [:Phoenix, :Channel]} | _]}), do: true
  defp channel_use?({:use, _, [{:__aliases__, _, _web}, :channel]}), do: true
  defp channel_use?(_statement), do: false

  # Linhas dos `handle_in/3` cujo corpo não chega ao `revalidate/1`.
  defp unchecked_handle_in(%{clauses: clauses}) do
    revalidating = revalidating(clauses)

    for %{name: :handle_in} = clause <- clauses,
        3 in clause.arities,
        not reaches?(clause, revalidating),
        do: clause.line
  end

  # Uma cláusula de `def`/`defp` direto no corpo do módulo, com as aridades que ela atende
  # (argumentos com valor padrão criam as menores) e os aliases em vigor. O corpo junta `do`,
  # `rescue`, `catch`, `else` e `after`.
  defp clause({kind, meta, [head, opts]}, aliases) when kind in [:def, :defp] and is_list(opts) do
    case name_and_args(head) do
      {name, args} ->
        defaults = Enum.count(args, &match?({:\\, _, _}, &1))

        [
          %{
            name: name,
            arities: Enum.to_list((length(args) - defaults)..length(args)),
            line: meta[:line],
            body: Keyword.values(opts),
            aliases: aliases
          }
        ]

      nil ->
        []
    end
  end

  defp clause(_statement, _aliases), do: []

  defp name_and_args({:when, _, [head | _guards]}), do: name_and_args(head)
  defp name_and_args({name, _, args}) when is_atom(name) and is_list(args), do: {name, args}
  defp name_and_args({name, _, context}) when is_atom(name) and is_atom(context), do: {name, []}
  defp name_and_args(_head), do: nil

  # `{nome, aridade}` das funções do módulo em que toda cláusula chega ao `revalidate/1`, direto
  # ou por outra função do módulo (repetido até estabilizar).
  defp revalidating(clauses) do
    by_function =
      clauses
      |> Enum.flat_map(fn clause -> Enum.map(clause.arities, &{{clause.name, &1}, clause}) end)
      |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))

    Stream.iterate(MapSet.new(), fn known ->
      for {function, function_clauses} <- by_function,
          Enum.all?(function_clauses, &reaches?(&1, known)),
          into: MapSet.new(),
          do: function
    end)
    |> Stream.chunk_every(2, 1)
    |> Enum.find_value(fn [a, b] -> if MapSet.equal?(a, b), do: a end)
  end

  # Os aliases da função valem a partir dos do módulo no ponto da definição.
  defp reaches?(%{body: body, aliases: module_aliases}, known) do
    aliases = Aliases.collect(body, module_aliases)

    {_ast, found?} =
      Macro.prewalk(body, false, fn
        _node, true ->
          {nil, true}

        {{:., _, [{:__aliases__, _, parts}, :revalidate]}, _, [_socket]} = node, false ->
          {node, Aliases.expand(parts, aliases) == @socket_session}

        {name, _, args} = node, false when is_atom(name) and is_list(args) ->
          {node, MapSet.member?(known, {name, length(args)})}

        node, acc ->
          {node, acc}
      end)

    found?
  end

  defp issue(issue_meta, line) do
    format_issue(issue_meta,
      message: Message.message(Rules.fetch!(@rule_id)),
      trigger: "handle_in",
      line_no: line
    )
  end
end
