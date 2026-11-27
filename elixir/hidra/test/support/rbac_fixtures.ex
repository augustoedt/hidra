# Fixtures do RBAC: o catálogo de permissões e um resource de usuário com o bloco
# `permissions`, como o `hidra.install` vai gerar.

defmodule Hidra.Fixtures.Rbac.Permission do
  @moduledoc false
  use Ash.Type.Enum, values: [:users_read, :users_manage, :roles_manage]
end

defmodule Hidra.Fixtures.Rbac.User do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Rbac,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Hidra.Dsl.Permissions]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:email, :string, public?: true, allow_nil?: false)
  end

  actions do
    defaults([:read, :destroy, create: [:email], update: [:email]])
    read(:lookup_by_email)
  end

  permissions do
    realm(:internal)
    action(:read, :users_read)
    action([:create, :update, :destroy], :users_manage)
    public([:lookup_by_email])
  end
end

defmodule Hidra.Fixtures.Rbac do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(Hidra.Fixtures.Rbac.User)
  end
end
