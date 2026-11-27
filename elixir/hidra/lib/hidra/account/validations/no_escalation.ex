defmodule Hidra.Account.Validations.NoEscalation do
  @moduledoc """
  Validação das actions que editam papéis: quem edita não concede, a um papel, permissão que não
  tem, e permissão reservada (`Hidra.Access.reserved_permissions/0`) não vai para papel editável
  (`built_in?: false`).

      update :update do
        accept [:name, :permissions]
        validate Hidra.Account.Validations.NoEscalation
      end

  Compara só o argumento ou atributo `permissions` da mudança, sem ler o banco: é atômica.
  """

  use Ash.Resource.Validation

  alias Ash.Changeset

  @impl true
  def validate(changeset, _opts, context) do
    permissions = Changeset.get_attribute(changeset, :permissions) || []
    built_in? = Changeset.get_attribute(changeset, :built_in?) == true
    reserved = Enum.filter(permissions, &(&1 in Hidra.Access.reserved_permissions()))
    missing = Hidra.Access.missing_permissions(context.actor, permissions)

    cond do
      reserved != [] and not built_in? ->
        {:error,
         field: :permissions,
         message: "permissão reservada não vai para papel editável: #{Enum.join(reserved, ", ")}"}

      missing != [] ->
        {:error,
         field: :permissions,
         message: "quem edita não tem as permissões #{Enum.join(missing, ", ")}"}

      true ->
        :ok
    end
  end

  @impl true
  def atomic(changeset, opts, context), do: validate(changeset, opts, context)
end
