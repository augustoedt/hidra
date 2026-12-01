defmodule Hidra.Tenancy.Verify do
  @moduledoc """
  Regras `tenant/*` de um resource de tenant, chamadas por `Hidra.Modules.Tenant.verify_domain/1`:
  `identity-scoped`, `bypass-needs-policy`, `generic-action-policy` e `oban-lists-tenants`.
  """

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier
  alias Spark.Dsl.Extension

  @bypass [:bypass, :bypass_all, :allow_global]

  @doc "Erros das regras para o resource."
  @spec resource(map(), module()) :: [Exception.t()]
  def resource(dsl, resource) do
    identities(dsl, resource) ++ actions(dsl, resource) ++ oban(dsl, resource)
  end

  defp identities(dsl, resource) do
    reasons = reasons(resource)

    for identity <- Info.identities(resource),
        identity.all_tenants?,
        not Hidra.Tenancy.adr?(reasons[identity.name] || "") do
      Verifier.error(
        "tenant/identity-scoped",
        dsl,
        "#{inspect(resource)}, identity #{inspect(identity.name)} vale entre todos os tenants sem ADR",
        [:resources]
      )
    end
  end

  defp actions(dsl, resource) do
    conditions = conditions(resource)

    for action <- Info.actions(resource),
        error = action_error(dsl, resource, action, conditions) do
      error
    end
  end

  defp action_error(dsl, resource, action, conditions) do
    cond do
      Map.get(action, :multitenancy) in @bypass and
          not (covered?(action, conditions, false) and
                   Hidra.Tenancy.adr?(action.description || "")) ->
        Verifier.error(
          "tenant/bypass-needs-policy",
          dsl,
          "#{inspect(resource)}.#{action.name} ignora o tenant sem policy própria e ADR na description",
          [:resources]
        )

      action.type == :action and not covered?(action, conditions, true) and
          not auth_action?(action, conditions) ->
        Verifier.error(
          "tenant/generic-action-policy",
          dsl,
          "#{inspect(resource)}.#{action.name} é generic action sem policy própria",
          [:resources]
        )

      true ->
        nil
    end
  end

  # Condições das policies: `action(:x)` cobre a action x; `action_type(:action)` cobre as generic
  # actions (quando `by_type?`).
  defp covered?(action, conditions, by_type?) do
    Enum.any?(conditions, fn
      {Ash.Policy.Check.Action, opts} -> action.name in List.wrap(opts[:action])
      {Ash.Policy.Check.ActionType, opts} -> by_type? and action.type in List.wrap(opts[:type])
      _ -> false
    end)
  end

  # Generic action do próprio AshAuthentication (reset de senha, sair de todos os aparelhos): ela
  # só é chamada pelo fluxo de login, que o bypass `AshAuthenticationInteraction` do resource cobre.
  defp auth_action?(%{run: {module, _opts}}, conditions) do
    String.starts_with?(inspect(module), "AshAuthentication.") and
      Enum.any?(conditions, fn
        {check, _opts} ->
          inspect(check) == "AshAuthentication.Checks.AshAuthenticationInteraction"

        _ ->
          false
      end)
  end

  defp auth_action?(_action, _conditions), do: false

  defp conditions(resource) do
    resource
    |> Ash.Policy.Info.policies()
    |> Enum.flat_map(&List.wrap(Map.get(&1, :condition)))
  end

  defp oban(dsl, resource) do
    if Enum.any?(Spark.extensions(resource), &(inspect(&1) == "AshOban")) do
      global = Extension.get_opt(resource, [:oban], :list_tenants, nil)

      for trigger <- Extension.get_entities(resource, [:oban, :triggers]),
          is_nil(global) and is_nil(Map.get(trigger, :list_tenants)) do
        Verifier.error(
          "tenant/oban-lists-tenants",
          dsl,
          "#{inspect(resource)}, trigger #{inspect(trigger.name)} sem list_tenants",
          [:resources]
        )
      end
    else
      []
    end
  end

  defp reasons(resource) do
    if Hidra.Dsl.Tenancy in Spark.extensions(resource),
      do: Extension.get_opt(resource, [:tenancy], :all_tenants, []),
      else: []
  end
end
