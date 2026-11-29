defmodule Hidra.Rules do
  @moduledoc """
  Catálogo das regras do Hidra: junta as regras dos módulos carregados (`Hidra.Modules`; cada
  módulo declara as suas em `rules/0`, ADR 0021).

  É a fonte única do texto das regras: os checks Credo, o `mix hidra.check` e o
  `mix hidra.explain` leem daqui. Uma regra nova entra neste catálogo junto com o teste do
  caso proibido e do caso permitido (ver `docs/spec/05-lint-e-check.md` no repositório do Hidra).
  """

  alias Hidra.Rule

  @doc """
  Regras de todos os módulos carregados (`Hidra.Modules`), na ordem dos módulos, cada uma com o
  campo `module` preenchido.
  """
  @spec all() :: [Rule.t()]
  def all do
    Enum.flat_map(Hidra.Modules.loaded(), fn impl ->
      if function_exported?(impl, :rules, 0),
        do: Enum.map(impl.rules(), &%{&1 | module: impl.name()}),
        else: []
    end)
  end

  @doc "Regras dos módulos ligados (`Hidra.Modules.resolve/1`), na ordem do catálogo."
  @spec for_modules([atom()]) :: [Rule.t()]
  def for_modules(modules), do: Enum.filter(all(), &(&1.module in modules))

  @doc "Busca uma regra pelo id."
  @spec fetch(String.t()) :: {:ok, Rule.t()} | :error
  def fetch(id) do
    case Enum.find(all(), &(&1.id == id)) do
      nil -> :error
      rule -> {:ok, rule}
    end
  end

  @doc "Busca uma regra pelo id e falha se ela não existir."
  @spec fetch!(String.t()) :: Rule.t()
  def fetch!(id) do
    case fetch(id) do
      {:ok, rule} -> rule
      :error -> raise ArgumentError, "regra desconhecida: #{inspect(id)}"
    end
  end

  @doc "Ids parecidos com o informado, para sugerir quando o id não existe."
  @spec similar(String.t()) :: [String.t()]
  def similar(id) do
    all()
    |> Enum.map(& &1.id)
    |> Enum.filter(&(String.jaro_distance(&1, id) > 0.75 or String.contains?(&1, id)))
  end
end
