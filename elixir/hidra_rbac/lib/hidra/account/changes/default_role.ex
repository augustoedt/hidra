defmodule Hidra.Account.Changes.DefaultRole do
  @moduledoc """
  Na criação da conta, dá o papel de `key` configurada (`default_role` do bloco `account`) do
  mesmo realm, quando nenhum `role_id` foi definido. Lê o papel com o ator de sistema. Com o
  módulo tenant (papel com `tenant_id`), o papel é o do tenant da conta.
  """

  use Ash.Resource.Change

  require Ash.Query

  alias Ash.Changeset
  alias Hidra.Access.Tenant
  alias Hidra.Dsl.Account.Info

  @impl true
  def change(changeset, opts, _context) do
    if Changeset.get_attribute(changeset, :role_id) do
      changeset
    else
      Changeset.before_action(changeset, &put_default(&1, opts[:key]))
    end
  end

  defp put_default(changeset, key) do
    realm = Changeset.get_attribute(changeset, :realm)

    role_resource = Info.account_role_resource!(changeset.resource)

    role_resource
    |> Ash.Query.filter(key == ^key and realm == ^realm)
    |> Tenant.same_tenant(
      role_resource,
      Changeset.get_attribute(changeset, :tenant_id)
    )
    |> Ash.read_one(actor: Hidra.Access.system_actor())
    |> case do
      {:ok, %{id: id}} ->
        Changeset.force_change_attribute(changeset, :role_id, id)

      _ ->
        Changeset.add_error(changeset,
          field: :role_id,
          message: "o papel padrão #{key} do realm #{realm} não existe; rode o seed dos papéis"
        )
    end
  end
end
