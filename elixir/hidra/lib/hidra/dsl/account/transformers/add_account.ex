defmodule Hidra.Dsl.Account.Transformers.AddAccount do
  @moduledoc """
  Acrescenta ao resource de usuário o que o bloco `account` declara (ver `Hidra.Dsl.Account`).

  Roda antes dos transformers do próprio Ash (`Ash.Resource.Transformers.*`), para o
  `belongs_to :role` virar atributo `role_id` e as actions geradas entrarem nos defaults como as
  escritas à mão.
  """

  use Spark.Dsl.Transformer

  alias Ash.Resource.Builder
  alias Hidra.Dsl.Account.Info

  @impl true
  def before?(module), do: match?(["Ash", "Resource", "Transformers" | _], Module.split(module))

  @impl true
  def transform(dsl_state) do
    profiles = Info.account(dsl_state)
    realms = Enum.map(profiles, & &1.realm)

    dsl_state
    |> Builder.add_new_attribute(:realm, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: realms]
    )
    |> Builder.add_new_attribute(:status, :atom,
      allow_nil?: false,
      default: :active,
      public?: true,
      constraints: [one_of: [:active, :suspended]]
    )
    |> Builder.add_new_relationship(:belongs_to, :role, Info.account_role_resource!(dsl_state),
      public?: true
    )
    |> add_profiles(profiles)
    |> Builder.add_new_calculation(
      :profile,
      Ash.Type.Union,
      {Hidra.Account.Calculations.Profile, realms: realms},
      public?: true,
      constraints: [types: union_types(profiles)]
    )
    |> Builder.add_new_action(:update, :assign_role,
      accept: [],
      require_atomic?: false,
      arguments: [Builder.build_action_argument(:role_id, :uuid, allow_nil?: false)],
      changes: [Builder.build_action_change(Hidra.Account.Changes.AssignRole)]
    )
    |> add_default_role(Info.account_default_role(dsl_state))
  end

  defp add_profiles(dsl_state, profiles) do
    Enum.reduce(profiles, dsl_state, fn profile, dsl ->
      Builder.add_new_relationship(
        dsl,
        :has_one,
        Info.profile_relationship(profile.realm),
        profile.resource,
        destination_attribute: :user_id,
        public?: true
      )
    end)
  end

  defp union_types(profiles) do
    Enum.map(profiles, fn profile ->
      {profile.realm, [type: :struct, constraints: [instance_of: profile.resource]]}
    end)
  end

  defp add_default_role(dsl_state, {:ok, key}) when is_atom(key) and not is_nil(key),
    do:
      Builder.add_change(dsl_state, {Hidra.Account.Changes.DefaultRole, key: key}, on: [:create])

  defp add_default_role(dsl_state, _none), do: dsl_state
end
