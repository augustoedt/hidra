defmodule Hidra.Dsl.Permissions.Info do
  @moduledoc """
  Leitura do bloco `permissions` de um resource (aceita o módulo ou o `dsl_state`).
  Gerado pelo `Spark.InfoGenerator`: `permissions_realm/1`, `permissions/1`.
  """

  use Spark.InfoGenerator, extension: Hidra.Dsl.Permissions, sections: [:permissions]

  alias Hidra.Dsl.Permissions.{Action, Internal, Own, Public}

  @doc "Permissão exigida por uma action, `:public`, `:internal`, ou `nil` se não foi declarada."
  @spec permission_for(module() | map(), atom()) :: atom() | :public | :internal | nil
  def permission_for(resource, action_name) do
    Enum.find_value(permissions(resource), fn
      %Action{actions: actions, permission: p} -> if action_name in actions, do: p
      %Public{actions: actions} -> if action_name in actions, do: :public
      %Internal{actions: actions} -> if action_name in actions, do: :internal
      %Own{} -> nil
    end) || if(own_for(resource, action_name), do: :own)
  end

  @doc "Entrada `own` que cobre a action (`%Own{}`), ou `nil`."
  @spec own_for(module() | map(), atom()) :: Own.t() | nil
  def own_for(resource, action_name) do
    Enum.find(
      permissions(resource),
      &(match?(%Own{actions: actions} when is_list(actions), &1) and action_name in &1.actions)
    )
  end

  @doc "Nomes de todas as actions citadas no bloco."
  @spec declared_actions(module() | map()) :: [atom()]
  def declared_actions(resource) do
    Enum.flat_map(permissions(resource), & &1.actions)
  end
end
