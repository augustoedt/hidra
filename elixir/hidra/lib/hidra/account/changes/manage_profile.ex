defmodule Hidra.Account.Changes.ManageProfile do
  @moduledoc """
  Cria o perfil do realm da conta junto com ela, a partir do argumento `profile` (mapa), com
  `manage_relationship` (guia Multi-Step Actions: registros relacionados que vêm na entrada).

      create :register do
        accept [:email, :realm]
        argument :profile, :map, allow_nil?: false
        change Hidra.Account.Changes.ManageProfile
      end
  """

  use Ash.Resource.Change

  alias Ash.Changeset
  alias Hidra.Dsl.Account.Info

  @impl true
  def change(changeset, _opts, _context) do
    realm = Changeset.get_attribute(changeset, :realm)
    profile = Changeset.get_argument(changeset, :profile)

    cond do
      is_nil(profile) ->
        changeset

      realm not in Info.realms(changeset.resource) ->
        Changeset.add_error(changeset, field: :realm, message: "realm sem perfil declarado")

      true ->
        Changeset.manage_relationship(
          changeset,
          Info.profile_relationship(realm),
          profile,
          type: :create
        )
    end
  end
end
