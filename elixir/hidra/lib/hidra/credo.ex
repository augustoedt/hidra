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
    Hidra.Credo.Check.NoSilentDisable
  ]

  @doc "Checks Credo que o plugin liga."
  @spec checks() :: [module()]
  def checks, do: @checks

  @doc false
  def init(exec) do
    register_default_config(exec, default_config())
  end

  defp default_config do
    checks = Enum.map_join(@checks, ", ", &"{#{inspect(&1)}, []}")

    """
    %{configs: [%{name: "default", checks: %{extra: [#{checks}]}}]}
    """
  end
end
