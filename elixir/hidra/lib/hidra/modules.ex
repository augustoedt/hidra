defmodule Hidra.Modules do
  @moduledoc """
  Registro dos módulos do Hidra (ADR 0021): um núcleo de lint e módulos opcionais que o projeto
  escolhe. Cada módulo implementa `Hidra.Module`; o núcleo usa os que estiverem carregados (quando
  os módulos virarem pacotes, os que estiverem nas dependências do projeto).

  O projeto declara os módulos em `config :hidra, modules: [:accounts, :rbac, ...]`; as dependências
  entram sozinhas (pedir `:admin` traz `:accounts` e `:rbac`) e o núcleo está sempre ligado. Sem a
  config, todos os módulos carregados ficam ligados (projetos anteriores à modularização).
  """

  # Implementações conhecidas, na ordem de instalação. Só as carregadas valem.
  @candidates [
    Hidra.Modules.Core,
    Hidra.Modules.Accounts,
    Hidra.Modules.Rbac,
    Hidra.Modules.Admin,
    Hidra.Modules.Api,
    Hidra.Modules.Audit,
    Hidra.Modules.Typescript,
    Hidra.Modules.Tenant,
    Hidra.Modules.Ratelimit,
    Hidra.Modules.Storage
  ]

  @doc "Implementações carregadas (`Hidra.Module`), na ordem de instalação."
  @spec loaded() :: [module()]
  # `ensure_compiled`, não `ensure_loaded?`: os checks do Credo leem o catálogo de regras em tempo
  # de compilação, e numa compilação do zero (o Hidra como dependência de um projeto) a
  # implementação pode ainda não estar compilada; `ensure_compiled` espera por ela.
  def loaded, do: Enum.filter(@candidates, &match?({:module, _}, Code.ensure_compiled(&1)))

  @doc "Módulos carregados, com dependências e descrição."
  @spec all() :: [map()]
  def all,
    do:
      Enum.map(
        loaded(),
        &%{name: &1.name(), requires: &1.requires(), description: &1.description()}
      )

  @doc "Nomes dos módulos carregados."
  @spec names() :: [atom()]
  def names, do: Enum.map(loaded(), & &1.name())

  @doc "Implementação de um módulo pelo nome, ou `nil`."
  @spec impl(atom()) :: module() | nil
  def impl(name), do: Enum.find(loaded(), &(&1.name() == name))

  @doc """
  Módulos ligados a partir da lista declarada (`nil` liga todos), com o núcleo e as dependências.
  Devolve `{:error, desconhecidos}` se a lista tem nomes que não existem.
  """
  @spec resolve([atom()] | nil) :: {:ok, [atom()]} | {:error, [atom()]}
  def resolve(nil), do: {:ok, names()}

  def resolve(declared) when is_list(declared) do
    names = names()

    case Enum.reject(declared, &(&1 in names)) do
      [] -> {:ok, Enum.filter(names, &(&1 in closure([:core | declared])))}
      unknown -> {:error, unknown}
    end
  end

  defp closure(names) do
    expanded = names |> Enum.flat_map(&[&1 | requires(&1)]) |> Enum.uniq()
    if length(expanded) == length(names), do: names, else: closure(expanded)
  end

  defp requires(name), do: name |> impl() |> then(&if(&1, do: &1.requires(), else: []))

  @doc """
  Módulos ligados no projeto que está compilando (`config :hidra, :modules` já carregada), para os
  verifiers.
  """
  @spec compiling() :: [atom()]
  def compiling do
    case :hidra |> Application.get_env(:modules) |> resolve() do
      {:ok, modules} -> modules
      {:error, _unknown} -> names()
    end
  end

  @doc "Módulos ligados no projeto em `root` (lê `config :hidra, :modules` do `config/config.exs`)."
  @spec enabled(String.t()) :: [atom()]
  def enabled(root) do
    case root |> Hidra.Project.hidra_config() |> Keyword.get(:modules) |> resolve() do
      {:ok, modules} -> modules
      {:error, _unknown} -> names()
    end
  end
end
