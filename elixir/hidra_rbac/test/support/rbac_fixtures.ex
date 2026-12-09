# Fixtures do RBAC e das contas, como o `hidra.install` vai gerar: o catálogo de permissões, o
# papel, um `User` com o bloco `account` e um perfil por realm (ADR 0015).

defmodule Hidra.Fixtures.Rbac.Permission do
  @moduledoc false
  use Ash.Type.Enum,
    values: [:users_read, :users_manage, :roles_manage, :internal_owner, :system]
end

defmodule Hidra.Fixtures.Rbac.Role do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Rbac,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Hidra.Dsl.Permissions]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :key, :string, allow_nil?: false, public?: true
    attribute :name, :string, public?: true
    attribute :realm, :atom, allow_nil?: false, public?: true

    attribute :permissions, {:array, Hidra.Fixtures.Rbac.Permission},
      default: [],
      public?: true

    attribute :built_in?, :boolean, default: false, public?: true
  end

  actions do
    defaults [:read]

    create :create do
      accept [:key, :name, :realm, :permissions]
      validate Hidra.Account.Validations.NoEscalation
    end

    create :seed do
      accept [:key, :name, :realm, :permissions, :built_in?]
    end

    update :update do
      accept [:name, :permissions]
      validate Hidra.Account.Validations.NoEscalation
    end

    destroy :destroy do
      primary? true
      require_atomic? false
      validate {Hidra.Account.Validations.RoleNotInUse, users: Hidra.Fixtures.Rbac.User}
    end
  end

  permissions do
    realm :backoffice
    action [:read, :create, :update, :destroy], :roles_manage
    internal [:seed]
  end
end

defmodule Hidra.Fixtures.Rbac.BackofficeProfile do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Rbac,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Hidra.Dsl.Permissions]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :department, :string, public?: true
  end

  relationships do
    belongs_to :user, Hidra.Fixtures.Rbac.User, public?: true
  end

  actions do
    defaults [:read, create: [:department]]
  end

  permissions do
    realm :backoffice
    action :read, :users_read
    action :create, :users_manage
    own([:read], via: :user)
  end
end

defmodule Hidra.Fixtures.Rbac.ProductProfile do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Rbac,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Hidra.Dsl.Permissions]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :document, :string, public?: true
  end

  relationships do
    belongs_to :user, Hidra.Fixtures.Rbac.User, public?: true
  end

  actions do
    defaults [:read, create: [:document]]
  end

  permissions do
    realm :product
    action :read, :users_read
    action :create, :users_manage
  end
end

defmodule Hidra.Fixtures.Rbac.User do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Rbac,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Hidra.Dsl.Account, Hidra.Dsl.Permissions]

  ets do
    private? true
  end

  account do
    role_resource Hidra.Fixtures.Rbac.Role
    default_role :member
    profile :backoffice, Hidra.Fixtures.Rbac.BackofficeProfile
    profile :product, Hidra.Fixtures.Rbac.ProductProfile
  end

  attributes do
    uuid_primary_key :id
    attribute :email, :string, public?: true, allow_nil?: false
  end

  actions do
    defaults [:read, :destroy, update: [:email]]
    read :lookup_by_email
    read :get_by_subject

    create :create do
      primary? true
      accept [:email, :realm]
      argument :profile, :map
      change Hidra.Account.Changes.ManageProfile
    end
  end

  permissions do
    realm :backoffice
    action :read, :users_read
    action [:create, :update, :destroy, :assign_role], :users_manage
    own([:update])
    public [:lookup_by_email]
    internal [:get_by_subject]
  end
end

defmodule Hidra.Fixtures.Rbac.Trusted do
  @moduledoc false
  # Bypass escrito no resource (como o do AshAuthentication no `User`) e uma policy depois dele:
  # as policies geradas pelo `permissions` entram depois do bypass e antes da policy.
  use Ash.Resource,
    domain: Hidra.Fixtures.Rbac,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [Hidra.Dsl.Permissions]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, public?: true
  end

  actions do
    defaults [:read, create: [:name]]
  end

  permissions do
    realm :backoffice
    action :read, :users_read
    action :create, :users_manage
  end

  policies do
    bypass context_equals(:trusted?, true) do
      authorize_if always()
    end

    policy action_type(:read) do
      description "escrita: depois das geradas"
      authorize_if always()
    end
  end
end

defmodule Hidra.Fixtures.Rbac do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Rbac.Role
    resource Hidra.Fixtures.Rbac.BackofficeProfile
    resource Hidra.Fixtures.Rbac.ProductProfile
    resource Hidra.Fixtures.Rbac.User
    resource Hidra.Fixtures.Rbac.Trusted
  end
end

defmodule Hidra.Fixtures.Base.Note do
  @moduledoc false
  # Resource com `use Hidra.Resource`, sem authorizer nem extensão declarados.
  use Hidra.Resource,
    domain: Hidra.Fixtures.Base,
    data_layer: Ash.DataLayer.Ets,
    extensions: [Hidra.Dsl.Permissions]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
  end

  actions do
    defaults [:read]
  end

  permissions do
    realm :backoffice
    action :read, :users_read
  end
end

defmodule Hidra.Fixtures.Base do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Base.Note
  end
end
