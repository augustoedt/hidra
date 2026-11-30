defmodule Hidra.Tenancy do
  @moduledoc """
  Consultas do módulo tenant (ADR 0022): qual é o resource de tenant do projeto
  (`config :hidra, tenant_resource: MeuApp.Platform.Tenant`) e como cada resource se declara.
  """

  alias Ash.Resource.Info
  alias Spark.Dsl.Extension

  @adr ~r/\bADR[- ]?\d+/i

  @doc "Resource de tenant do projeto, ou `nil`."
  @spec tenant_resource() :: module() | nil
  def tenant_resource, do: Application.get_env(:hidra, :tenant_resource)

  @doc "Se o texto cita um ADR (`ADR-0003`)."
  @spec adr?(String.t()) :: boolean()
  def adr?(text), do: Regex.match?(@adr, text)

  @doc """
  Como o resource se declara: `:tenant` (multitenancy por atributo do Ash), `:global` (com
  motivo), `:tenant_resource` (o próprio tenant) ou `nil` (sem declaração).
  """
  @spec kind(module()) :: :tenant | :global | :tenant_resource | nil
  def kind(resource) do
    cond do
      resource == tenant_resource() -> :tenant_resource
      Info.multitenancy_strategy(resource) == :attribute -> :tenant
      global_reason(resource) -> :global
      true -> nil
    end
  end

  @doc "Se o resource tem a policy de tenant do ator (`Hidra.Tenancy.Checks.ActorTenant`)."
  @spec actor_tenant_policy?(module()) :: boolean()
  def actor_tenant_policy?(resource) do
    resource
    |> Ash.Policy.Info.policies()
    |> Enum.flat_map(&checks/1)
    |> Enum.any?(&(&1 == Hidra.Tenancy.Checks.ActorTenant))
  end

  defp checks(%{policies: policies}), do: Enum.flat_map(policies, &checks/1)
  defp checks(%{check_module: module}), do: [module]
  defp checks(_other), do: []

  @doc "Motivo de um resource global, ou `nil`."
  @spec global_reason(module()) :: String.t() | nil
  def global_reason(resource) do
    if Hidra.Dsl.Tenancy in Spark.extensions(resource),
      do: Extension.get_opt(resource, [:tenancy], :global, nil)
  end
end
