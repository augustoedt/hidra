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
  alias Spark.Dsl.Extension
  alias Spark.Error.DslError

  @impl true
  def before?(module), do: match?(["Ash", "Resource", "Transformers" | _], Module.split(module))

  @impl true
  def transform(dsl_state) do
    with :ok <- check_default_role(dsl_state),
         :ok <- check_rbac(dsl_state),
         do: add(dsl_state)
  end

  # O papel (`role_resource`) é ligado pelo módulo rbac (transformer do `Hidra.Dsl.Permissions`);
  # aqui só se confere que ele está presente.
  defp check_rbac(dsl_state) do
    rbac? = Hidra.Dsl.Permissions in Extension.get_persisted(dsl_state, :extensions, [])

    case Info.account_role_resource(dsl_state) do
      {:ok, role} when not is_nil(role) and not rbac? ->
        {:error,
         DslError.exception(
           path: [:account, :role_resource],
           message:
             "`role_resource` precisa do módulo rbac (`Hidra.Dsl.Permissions` no resource). " <>
               "Rode `mix hidra.rbac.install --yes` ou tire o `role_resource`."
         )}

      _ ->
        :ok
    end
  end

  defp check_default_role(dsl_state) do
    case {Info.account_role_resource(dsl_state), Info.account_default_role(dsl_state)} do
      {:error, {:ok, key}} when not is_nil(key) ->
        {:error,
         DslError.exception(
           path: [:account, :default_role],
           message:
             "`default_role #{inspect(key)}` precisa de `role_resource`: sem o módulo rbac a conta " <>
               "não tem papel. Tire o `default_role` ou rode `mix hidra.rbac.install --yes`."
         )}

      _ ->
        :ok
    end
  end

  defp add(dsl_state) do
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
    |> add_profiles(profiles)
    |> Builder.add_new_calculation(
      :profile,
      Ash.Type.Union,
      {Hidra.Account.Calculations.Profile, realms: realms},
      public?: true,
      constraints: [types: union_types(profiles)]
    )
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
end
