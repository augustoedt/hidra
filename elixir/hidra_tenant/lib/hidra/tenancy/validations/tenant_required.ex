defmodule Hidra.Tenancy.Validations.TenantRequired do
  @moduledoc """
  Conta de realm de tenant precisa de tenant (ADR 0006): o `tenant_id` do changeset ou o tenant da
  chamada (`tenant:`), que o Ash só copia para o atributo depois das validações.

      validate {Hidra.Tenancy.Validations.TenantRequired, realms: [:product]}
  """

  use Ash.Resource.Validation

  alias Ash.Changeset

  @impl true
  def init(opts), do: {:ok, Keyword.put_new(opts, :realms, [])}

  @impl true
  def validate(changeset, opts, _context) do
    realm = Changeset.get_attribute(changeset, :realm)

    if realm in opts[:realms] and is_nil(Changeset.get_attribute(changeset, :tenant_id)) and
         is_nil(changeset.tenant) do
      {:error, field: :tenant_id, message: "conta do realm #{realm} precisa de tenant"}
    else
      :ok
    end
  end
end
