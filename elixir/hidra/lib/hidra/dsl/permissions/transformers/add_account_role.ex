defmodule Hidra.Dsl.Permissions.Transformers.AddAccountRole do
  @moduledoc """
  Módulo rbac: liga o papel na conta. Num resource com o bloco `account` e `role_resource`
  (`Hidra.Dsl.Account`), acrescenta o `belongs_to :role`, a action `assign_role` e, com
  `default_role`, a change que dá esse papel na criação.

  Fica no rbac, não em accounts (ADR 0021): accounts só guarda as opções, e quem usa papel é o
  módulo de permissões. Roda antes dos transformers do Ash, como o de contas, para o `role_id`
  virar atributo.
  """

  use Spark.Dsl.Transformer

  alias Ash.Resource.Builder
  alias Hidra.Dsl.Account.Info
  alias Spark.Dsl.Extension

  @impl true
  def before?(module), do: match?(["Ash", "Resource", "Transformers" | _], Module.split(module))

  @impl true
  def transform(dsl_state) do
    case role_resource(dsl_state) do
      nil ->
        {:ok, dsl_state}

      role ->
        dsl_state |> add_role(role) |> add_default_role(Info.account_default_role(dsl_state))
    end
  end

  defp role_resource(dsl_state) do
    if Hidra.Dsl.Account in Extension.get_persisted(dsl_state, :extensions, []) do
      case Info.account_role_resource(dsl_state) do
        {:ok, role} -> role
        _ -> nil
      end
    end
  end

  defp add_role(dsl_state, role_resource) do
    dsl_state
    |> Builder.add_new_relationship(:belongs_to, :role, role_resource, public?: true)
    |> Builder.add_new_action(:update, :assign_role,
      accept: [],
      require_atomic?: false,
      arguments: [Builder.build_action_argument(:role_id, :uuid, allow_nil?: false)],
      changes: [Builder.build_action_change(Hidra.Account.Changes.AssignRole)]
    )
  end

  defp add_default_role(dsl_state, {:ok, key}) when is_atom(key) and not is_nil(key),
    do:
      Builder.add_change(dsl_state, {Hidra.Account.Changes.DefaultRole, key: key}, on: [:create])

  defp add_default_role(dsl_state, _none), do: dsl_state
end
