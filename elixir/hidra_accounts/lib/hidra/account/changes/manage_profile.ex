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
  """

  use Ash.Resource.Change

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
        resource = profile_resource(changeset.resource, realm)

        Changeset.after_action(changeset, fn _changeset, user ->
          create_profile(user, resource, profile)
        end)
    end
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
