defmodule Hidra.Access.Tenant do
  @moduledoc """
  O que o RBAC faz quando o projeto tem o módulo tenant (ADR 0022), sem depender dele: o papel e a
  conta têm `tenant_id`, o papel atribuído tem de ser do tenant da conta, e o scope da requisição
  leva o tenant da conta (o tenant vem do ator, nunca de parâmetro; ADR 0006). Sem o campo, nada
  muda.
  """

  require Ash.Query

  alias Ash.Resource.Info

  @doc "Tenant da conta (`tenant_id`), ou `nil`."
  @spec of(term()) :: term()
  def of(%{tenant_id: tenant}), do: tenant
  def of(_user), do: nil

  @doc "Se o papel é do tenant (sem `tenant_id` no papel, sempre)."
  @spec same?(map(), term()) :: boolean()
  def same?(%{tenant_id: role_tenant}, tenant), do: role_tenant == tenant
  def same?(_role, _tenant), do: true

  @doc "Restringe a consulta de papéis ao tenant (`nil`: os da plataforma), se o papel tem tenant."
  @spec same_tenant(Ash.Query.t(), module(), term()) :: Ash.Query.t()
  def same_tenant(query, resource, tenant) do
    cond do
      is_nil(Info.attribute(resource, :tenant_id)) -> query
      is_nil(tenant) -> Ash.Query.filter(query, is_nil(tenant_id))
      true -> Ash.Query.filter(query, tenant_id == ^tenant)
    end
  end
end
