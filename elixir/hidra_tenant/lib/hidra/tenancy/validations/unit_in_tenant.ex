defmodule Hidra.Tenancy.Validations.UnitInTenant do
  @moduledoc """
  A unidade do registro é do mesmo tenant. A unidade é lida no tenant do changeset: unidade de outro
  tenant não é encontrada, e o `unit_id` é recusado. Gerada por `hidra.gen.resource --tenant --unit`,
  junto da chave estrangeira composta `(unit_id, tenant_id)` no Postgres.

      validations do
        validate {Hidra.Tenancy.Validations.UnitInTenant, unit: MeuApp.Platform.Unit},
          where: [changing(:unit_id)]
      end
  """

  use Ash.Resource.Validation

  require Ash.Query

  @impl true
  def init(opts) do
    if is_atom(opts[:unit]) and not is_nil(opts[:unit]),
      do: {:ok, opts},
      else: {:error, "informe o resource da unidade em `unit:`"}
  end

  @impl true
  def validate(changeset, opts, _context) do
    case Ash.Changeset.get_attribute(changeset, :unit_id) do
      nil -> :ok
      unit_id -> if same_tenant?(opts[:unit], unit_id, changeset.tenant), do: :ok, else: error()
    end
  end

  defp same_tenant?(_unit, _unit_id, nil), do: false

  defp same_tenant?(unit, unit_id, tenant) do
    unit
    |> Ash.Query.filter(id == ^unit_id)
    |> Ash.exists?(tenant: tenant, actor: Hidra.Actor.system())
  end

  defp error, do: {:error, field: :unit_id, message: "unidade não pertence a este tenant"}
end
