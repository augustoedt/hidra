defmodule Hidra.Account.Changes.ManageProfile do
  @moduledoc """
  Cria o perfil do realm da conta junto com ela, a partir do argumento `profile` (mapa).

      create :register do
        accept [:email, :realm]
        argument :profile, :map, allow_nil?: false
        change Hidra.Account.Changes.ManageProfile
      end

  Com `always?: true`, cria o perfil vazio quando nenhum `profile` veio (auto-cadastro por senha ou
  Google, ADR 0017). Action sem o argumento `profile` é tratada como "nenhum perfil veio".

  O perfil é criado num `after_action`, depois que o usuário já foi criado e autorizado, com o
  ator de sistema. Um `manage_relationship` aninhado cairia nas policies do perfil, e o contexto do
  login do AshAuthentication não chega à criação aninhada: quem se cadastra ainda não tem papel.
  Só chega aqui quem pôde criar o usuário, e o perfil aceita só os campos da action `create` dele.
  Com o módulo tenant, o perfil é criado no tenant da conta (`tenant_id`).

  Login pelo Google é um `create` com upsert pelo email: quando a conta já existe, a action devolve a
  conta gravada, com o realm dela (uma conta `backoffice` continua `backoffice`). Por isso o perfil
  sai do realm da conta devolvida, e só é criado quando ela ainda não tem um.
  """

  use Ash.Resource.Change

  require Ash.Query

  alias Ash.Changeset
  alias Hidra.Dsl.Account.Info

  @impl true
  def change(changeset, opts, _context) do
    realm = Changeset.get_attribute(changeset, :realm)
    profile = argument(changeset) || if(opts[:always?], do: %{})

    cond do
      is_nil(profile) ->
        changeset

      realm not in Info.realms(changeset.resource) ->
        Changeset.add_error(changeset, field: :realm, message: "realm sem perfil declarado")

      true ->
        Changeset.after_action(changeset, fn _changeset, user ->
          ensure_profile(user, profile)
        end)
    end
  end

  defp ensure_profile(user, params) do
    resource = profile_resource(user.__struct__, user.realm)

    if profile_exists?(resource, user),
      do: {:ok, user},
      else: create_profile(user, resource, params)
  end

  defp profile_exists?(resource, user) do
    resource
    |> Ash.Query.filter(user_id == ^user.id)
    |> Ash.exists?(actor: Hidra.Actor.system(), tenant: Map.get(user, :tenant_id))
  end

  defp create_profile(user, resource, params) do
    resource
    |> Changeset.for_create(:create, params,
      actor: Hidra.Actor.system(),
      tenant: Map.get(user, :tenant_id)
    )
    |> Changeset.force_change_attribute(:user_id, user.id)
    |> Ash.create()
    |> case do
      {:ok, _profile} -> {:ok, user}
      {:error, error} -> {:error, error}
    end
  end

  defp profile_resource(user_resource, realm) do
    user_resource
    |> Info.account()
    |> Enum.find(&(&1.realm == realm))
    |> Map.fetch!(:resource)
  end

  defp argument(changeset) do
    if Enum.any?(changeset.action.arguments, &(&1.name == :profile)),
      do: Changeset.get_argument(changeset, :profile)
  end
end
