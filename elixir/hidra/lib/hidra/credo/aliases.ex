defmodule Hidra.Credo.Aliases do
  @moduledoc """
  Resolve os `alias` de um arquivo para os checks do Credo que procuram chamadas a um módulo
  específico: `alias A.B`, `alias A.B, as: C` e `alias A.{B, C}`. Um check compara o módulo
  completo, e não só o último nome (`MeuApp.Actor` não é `Hidra.Actor`).

  Os `alias` são lidos na ordem em que aparecem, e um `alias` pode usar outro já declarado
  (`alias Hidra.Account` e depois `alias Account.SocketSession`).
  """

  @type t :: %{atom() => [atom()]}

  @doc """
  Nome curto => partes do módulo completo, para os `alias` do AST, na ordem em que aparecem e a
  partir de `initial` (os que já valiam).
  """
  @spec collect(Macro.t(), t()) :: t()
  def collect(ast, initial \\ %{}) do
    {_ast, found} =
      Macro.prewalk(ast, initial, fn
        {:alias, _, _} = node, acc -> {node, add(acc, node)}
        node, acc -> {node, acc}
      end)

    found
  end

  @doc """
  Os `alias` em vigor depois de uma instrução `alias` (as outras instruções não mudam nada). O
  módulo do `alias` é resolvido pelos que já valiam.
  """
  @spec add(t(), Macro.t()) :: t()
  def add(aliases, {:alias, _, [{:__aliases__, _, parts}]}) do
    full = expand(parts, aliases)
    Map.put(aliases, List.last(full), full)
  end

  def add(aliases, {:alias, _, [{:__aliases__, _, parts}, [as: {:__aliases__, _, [short]}]]}),
    do: Map.put(aliases, short, expand(parts, aliases))

  def add(aliases, {:alias, _, [{{:., _, [{:__aliases__, _, base}, :{}]}, _, children}]}) do
    base = expand(base, aliases)

    Enum.reduce(children, aliases, fn
      {:__aliases__, _, parts}, acc -> Map.put(acc, List.last(parts), base ++ parts)
      _other, acc -> acc
    end)
  end

  def add(aliases, _statement), do: aliases

  @doc "Partes do módulo como escritas na chamada, resolvidas pelos `alias` em vigor."
  @spec expand([atom()], t()) :: [atom()]
  def expand([head | rest] = parts, aliases) do
    case Map.fetch(aliases, head) do
      {:ok, full} -> full ++ rest
      :error -> parts
    end
  end
end
