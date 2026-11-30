defmodule Hidra.Tenancy.Checks.ActorTenant do
  @moduledoc """
  Check de policy para a criação em resource com `multitenancy global? true` (conta, perfil,
  papel): conta sem tenant (a plataforma) cria em qualquer tenant; conta com tenant, só no
  próprio. Na leitura, alteração e exclusão a mesma regra é um filtro
  (`expr(tenant_id == ^actor(:tenant_id))`), escrito no resource. Com `global? true` o Ash aceita
  consulta sem tenant, e sem esta policy uma conta de tenant leria os registros de todos
  (`tenant/global-needs-policy`).
  """

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "a conta não tem tenant ou cria no próprio tenant"

  @impl true
  def match?(actor, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    case actor_tenant(actor) do
      nil -> true
      tenant -> tenant_of(changeset) == tenant
    end
  end

  def match?(actor, _context, _opts), do: is_nil(actor_tenant(actor))

  defp tenant_of(changeset),
    do:
      Ash.Changeset.get_attribute(changeset, :tenant_id) ||
        Ash.ToTenant.to_tenant(changeset.tenant, changeset.resource)

  defp actor_tenant(%{tenant_id: tenant}), do: tenant
  defp actor_tenant(_actor), do: nil
end
