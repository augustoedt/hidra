# Domains e resources de teste para os verifiers de `Hidra.Domain`, no escopo do framework
# (usuários e papéis). Os domains não ligam a extensão: os testes chamam `verify/1` de cada
# verifier sobre `spark_dsl_config/0`, para que os casos proibidos não virem avisos na
# compilação dos testes.

defmodule Hidra.Fixtures.Api.Good.Role do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Api.Good,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshJsonApi.Resource]

  ets do
    private? true
  end

  json_api do
    type("role")
    default_fields([:id, :name, :user_count])
  end

  attributes do
    uuid_primary_key :id
    attribute(:name, :string, public?: true)
  end

  relationships do
    has_many(:users, Hidra.Fixtures.Api.Good.User, public?: true)
  end

  aggregates do
    count(:user_count, :users, public?: true)
  end

  actions do
    defaults [:read, :destroy, create: [:name], update: [:name]]

    read :list do
      prepare build(sort: [name: :asc])
      pagination(offset?: true, keyset?: true, default_limit: 25)
    end
  end

  policies do
    policy always() do
      authorize_if(actor_present())
    end
  end
end

defmodule Hidra.Fixtures.Api.Good.User do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Api.Good,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute(:email, :string, public?: true)
    attribute(:hashed_password, :string, sensitive?: true)
  end

  relationships do
    belongs_to(:role, Hidra.Fixtures.Api.Good.Role)
  end

  actions do
    defaults [:read]
  end

  policies do
    policy always() do
      authorize_if(actor_present())
    end
  end
end

defmodule Hidra.Fixtures.Api.Good do
  @moduledoc false
  use Ash.Domain, extensions: [AshJsonApi.Domain], validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Api.Good.Role
    resource Hidra.Fixtures.Api.Good.User
  end

  json_api do
    routes do
      base_route "/roles", Hidra.Fixtures.Api.Good.Role do
        index(:list)
        get(:read)
        post(:create)
        patch(:update, default_fields: [:id, :name])
        delete(:destroy, default_fields: [:id])
      end
    end
  end
end

defmodule Hidra.Fixtures.Api.Bad.Role do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Api.Bad,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshJsonApi.Resource],
    primary_read_warning?: false

  ets do
    private? true
  end

  json_api do
    type("role")
    default_fields([:id, :name, :user_count])

    routes do
      base("/legacy-roles")
      get(:read)
    end
  end

  attributes do
    uuid_primary_key :id
    attribute(:name, :string, public?: true)
  end

  relationships do
    has_many(:users, Hidra.Fixtures.Api.Bad.User, public?: true)
  end

  aggregates do
    count(:user_count, :users, public?: true)
  end

  actions do
    defaults [:destroy, create: [:name], update: [:name]]

    read :read do
      primary?(true)
      prepare build(sort: [name: :asc])
    end

    read(:list)
  end
end

defmodule Hidra.Fixtures.Api.Bad.User do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Api.Bad,
    data_layer: Ash.DataLayer.Ets

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
    attribute(:email, :string, public?: true)
    attribute(:hashed_password, :string, public?: true)
    attribute(:invite_token, :string, public?: true)
  end

  relationships do
    belongs_to(:role, Hidra.Fixtures.Api.Bad.Role)
  end

  actions do
    defaults [:read]
  end
end

defmodule Hidra.Fixtures.Api.Bad.Session do
  @moduledoc false
  # Read primário simples, mas uma preparation global vale para ele também.
  use Ash.Resource,
    domain: Hidra.Fixtures.Api.Bad,
    data_layer: Ash.DataLayer.Ets,
    primary_read_warning?: false

  ets do
    private? true
  end

  attributes do
    uuid_primary_key :id
  end

  preparations do
    prepare build(sort: [id: :asc])
  end

  actions do
    defaults [:read]
  end
end

defmodule Hidra.Fixtures.Api.Bad do
  @moduledoc false
  use Ash.Domain, extensions: [AshJsonApi.Domain], validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Api.Bad.Role do
      define :get_role, action: :read, get_by: [:id], default_options: [authorize?: false]
    end

    resource Hidra.Fixtures.Api.Bad.User
    resource Hidra.Fixtures.Api.Bad.Session
  end

  json_api do
    routes do
      base_route "/roles", Hidra.Fixtures.Api.Bad.Role do
        index(:list)
        patch(:update)
        delete(:destroy)
      end
    end
  end
end

defmodule Hidra.Fixtures.Api.Router do
  @moduledoc false
  use AshJsonApi.Router,
    domains: [Hidra.Fixtures.Api.Good],
    open_api_title: "Fixtures",
    open_api_version: "1.0"
end
