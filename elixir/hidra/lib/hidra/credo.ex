defmodule Hidra.Credo do
  @moduledoc """
  Plugin Credo do Hidra. Liga os checks do catálogo no projeto.

      # .credo.exs
      %{
        configs: [
          %{name: "default", plugins: [{Hidra.Credo, []}]}
        ]
      }
  """

  import Credo.Plugin

  @checks [
    Hidra.Credo.Check.NoAshInWeb,
    Hidra.Credo.Check.NoAuthorizeFalseInWeb,
    Hidra.Credo.Check.NoSystemActorInWeb,
    Hidra.Credo.Check.ActorFromSession,
    Hidra.Credo.Check.NoSilentDisable,
    Hidra.Credo.Check.NoEctoSchema,
    Hidra.Credo.Check.NoRepoOutsideAsh,
    Hidra.Credo.Check.KnownModuleKind,
    Hidra.Credo.Check.ResourceHasAccessTest,
    Hidra.Credo.Check.DomainWired
  ]

  @doc "Checks Credo que o plugin liga: os do núcleo e os dos módulos carregados (`credo_checks/0`)."
  @spec checks() :: [module()]
  def checks do
    modules =
      Hidra.Modules.loaded()
      |> Enum.filter(&function_exported?(&1, :credo_checks, 0))
      |> Enum.flat_map(& &1.credo_checks())

    @checks ++ modules
  end

  @doc false
  def init(exec) do
    register_default_config(exec, default_config())
  end

  defp default_config do
    checks = Enum.map_join(checks(), ", ", &"{#{inspect(&1)}, []}")

    """
    %{configs: [%{name: "default", checks: %{extra: [#{checks}]}}]}
    """
  end
end
