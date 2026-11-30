defmodule Hidra.Account.Changes.AssignRole do
  @moduledoc """
  Change da action `assign_role`: troca o papel da conta pelo `role_id` recebido, depois de
  conferir que

    * o papel existe e é do mesmo realm (e, com o módulo tenant, do mesmo tenant) da conta;
    * quem atribui tem todas as permissões do papel (`NoEscalation`), salvo quem tem uma permissão
      reservada (`Hidra.Access.reserved_permissions/0`).

  A leitura do papel fica num `before_action`: roda só ao executar a action, dentro da transação,
  e não a cada vez que o changeset é montado (um formulário remonta a cada tecla; guia
  Validations, opção `before_action?`). Por isso a action é `require_atomic? false`.
  """

  use Ash.Resource.Change

  alias Ash.Changeset
  alias Hidra.Access.Tenant
  alias Hidra.Dsl.Account.Info

  @impl true
  def change(changeset, _opts, context) do
    Changeset.before_action(changeset, &assign(&1, context.actor))
  end

  defp assign(changeset, actor) do
    role_id = Changeset.get_argument(changeset, :role_id)
    role_resource = Info.account_role_resource!(changeset.resource)

    case Ash.get(role_resource, role_id, actor: Hidra.Access.system_actor()) do
      {:ok, role} ->
        check(changeset, role, actor)

      {:error, _} ->
        Changeset.add_error(changeset, field: :role_id, message: "papel não encontrado")
    end
  end

  defp check(changeset, role, actor) do
    realm = Changeset.get_attribute(changeset, :realm)
    missing = Hidra.Access.missing_permissions(actor, role.permissions)

    cond do
      role.realm != realm ->
        Changeset.add_error(changeset,
          field: :role_id,
          message: "o papel é do realm #{role.realm}, e a conta é do realm #{realm}"
        )

      not Tenant.same?(role, Changeset.get_attribute(changeset, :tenant_id)) ->
        Changeset.add_error(changeset,
          field: :role_id,
          message: "o papel é de outro tenant"
        )

      missing != [] ->
        Changeset.add_error(changeset,
          field: :role_id,
          message: "quem atribui não tem as permissões #{Enum.join(missing, ", ")} do papel"
        )

      true ->
        Changeset.force_change_attribute(changeset, :role_id, role.id)
    end
  end
end
