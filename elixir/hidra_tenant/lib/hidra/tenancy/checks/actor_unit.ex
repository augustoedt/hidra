defmodule Hidra.Tenancy.Checks.ActorUnit do
  @moduledoc """
  Check de policy para a criação em resource com unidade (`hidra.gen.resource --tenant --unit`):
  conta sem unidade cria em qualquer unidade do tenant; conta com unidade, só na própria. Na
  leitura, alteração e exclusão a mesma regra é um filtro (`expr(unit_id == ^actor(:unit_id))`);
  na criação o Ash não aceita filtro, então este check compara o `unit_id` do changeset.
  """

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "a conta não tem unidade ou cria na própria unidade"

  @impl true
  def match?(actor, %{changeset: %Ash.Changeset{} = changeset}, _opts) do
    case actor_unit(actor) do
      nil -> true
      unit -> Ash.Changeset.get_attribute(changeset, :unit_id) == unit
    end
  end

  def match?(actor, _context, _opts), do: is_nil(actor_unit(actor))

  defp actor_unit(%{unit_id: unit}), do: unit
  defp actor_unit(_actor), do: nil
end
