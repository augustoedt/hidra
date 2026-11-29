defmodule Hidra.Modules do
  @moduledoc """
  Módulos do Hidra (ADR 0021): um núcleo de lint e módulos opcionais que o projeto escolhe.

  Cada regra do catálogo (`Hidra.Rules`) e cada etapa do `mix hidra.check` pertence a um módulo.
  O projeto declara os módulos em `config :hidra, modules: [:accounts, :rbac, ...]`; as dependências
  entram sozinhas (pedir `:admin` traz `:accounts` e `:rbac`) e o núcleo está sempre ligado. Sem a
  config, todos os módulos ficam ligados (projetos anteriores à modularização).
  """

  @modules [
    %{
      name: :core,
      requires: [],
      description: "lint de uso do Ash, Boundary, geradores e hidra.check"
    },
    %{name: :accounts, requires: [], description: "autenticação, User, realms e perfis"},
    %{
      name: :rbac,
      requires: [:accounts],
      description: "perfis de acesso, catálogo de permissões e policies"
    },
    %{name: :admin, requires: [:accounts, :rbac], description: "admin LiveView"},
    %{name: :api, requires: [], description: "JSON:API e contrato openapi.json"},
    %{name: :audit, requires: [], description: "auditoria com AshPaperTrail"}
  ]

  @names Enum.map(@modules, & &1.name)

  @doc "Módulos conhecidos, com dependências e descrição."
  @spec all() :: [map()]
  def all, do: @modules

  @doc "Nomes de todos os módulos."
  @spec names() :: [atom()]
  def names, do: @names

  @doc """
  Módulos ligados a partir da lista declarada (`nil` liga todos), com o núcleo e as dependências.
  Devolve `{:error, desconhecidos}` se a lista tem nomes que não existem.
  """
  @spec resolve([atom()] | nil) :: {:ok, [atom()]} | {:error, [atom()]}
  def resolve(nil), do: {:ok, @names}

  def resolve(declared) when is_list(declared) do
    case Enum.reject(declared, &(&1 in @names)) do
      [] -> {:ok, Enum.filter(@names, &(&1 in closure([:core | declared])))}
      unknown -> {:error, unknown}
    end
  end

  defp closure(names) do
    expanded = Enum.flat_map(names, &[&1 | requires(&1)]) |> Enum.uniq()
    if length(expanded) == length(names), do: names, else: closure(expanded)
  end

  defp requires(name), do: Enum.find(@modules, &(&1.name == name)).requires

  @doc "Módulos ligados no projeto em `root` (lê `config :hidra, :modules` do `config/config.exs`)."
  @spec enabled(String.t()) :: [atom()]
  def enabled(root) do
    case root |> Hidra.Project.hidra_config() |> Keyword.get(:modules) |> resolve() do
      {:ok, modules} -> modules
      {:error, _unknown} -> @names
    end
  end
end
