# Domains de teste do módulo tenant. Não ligam `Hidra.Domain`: os testes chamam
# `Hidra.Modules.Tenant.verify_domain/1` sobre `spark_dsl_config/0`, para o caso proibido não
# virar aviso na compilação.

defmodule Hidra.Fixtures.Tenancy.Tenant do
  @moduledoc false
  use Ash.Resource, domain: Hidra.Fixtures.Tenancy, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
    attribute :name, :string, allow_nil?: false, public?: true
    attribute :slug, :string, allow_nil?: false, public?: true
  end

  actions do
    defaults [:read, create: [:name, :slug]]
  end

  defimpl Ash.ToTenant do
    def to_tenant(%{id: id}, _resource), do: id
  end
end

defmodule Hidra.Fixtures.Tenancy.Note do
  @moduledoc false
  use Ash.Resource, domain: Hidra.Fixtures.Tenancy, data_layer: Ash.DataLayer.Ets

  multitenancy do
    strategy :attribute
    attribute :tenant_id
  end

  attributes do
    uuid_primary_key :id
    attribute :body, :string, public?: true
  end

  relationships do
    belongs_to :tenant, Hidra.Fixtures.Tenancy.Tenant, allow_nil?: false
  end

  actions do
    defaults [:read, :destroy, create: [:body], update: [:body]]
  end
end

defmodule Hidra.Fixtures.Tenancy.Plan do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Tenancy,
    data_layer: Ash.DataLayer.Ets,
    extensions: [Hidra.Dsl.Tenancy]

  tenancy do
    global("ADR-0001: o catálogo de planos é o mesmo para todos os clientes")
  end

  attributes do
    uuid_primary_key :id
  end

  actions do
    defaults [:read]
  end
end

defmodule Hidra.Fixtures.Tenancy.Unit do
  @moduledoc false
  use Ash.Resource, domain: Hidra.Fixtures.Tenancy, data_layer: Ash.DataLayer.Ets

  multitenancy do
    strategy :attribute
    attribute :tenant_id
  end

  attributes do
    uuid_primary_key :id
    attribute :name, :string, allow_nil?: false, public?: true
  end

  relationships do
    belongs_to :tenant, Hidra.Fixtures.Tenancy.Tenant, allow_nil?: false
  end

  actions do
    defaults [:read, create: [:name]]
  end
end

defmodule Hidra.Fixtures.Tenancy.Report do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Tenancy,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  multitenancy do
    strategy :attribute
    attribute :tenant_id
  end

  attributes do
    uuid_primary_key :id
    attribute :body, :string, public?: true
  end

  relationships do
    belongs_to :tenant, Hidra.Fixtures.Tenancy.Tenant, allow_nil?: false
    belongs_to :unit, Hidra.Fixtures.Tenancy.Unit, allow_nil?: false, public?: true
  end

  actions do
    defaults [:read, :destroy, create: [:body, :unit_id], update: [:body]]
  end

  policies do
    policy always() do
      authorize_if actor_present()
    end

    # Conta com unidade só alcança a própria unidade; conta sem unidade, o tenant todo.
    policy action_type(:create) do
      authorize_if Hidra.Tenancy.Checks.ActorUnit
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if expr(is_nil(^actor(:unit_id)))
      authorize_if expr(unit_id == ^actor(:unit_id))
    end
  end
end

defmodule Hidra.Fixtures.Tenancy.Member do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Tenancy,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  multitenancy do
    strategy :attribute
    attribute :tenant_id
    global? true
  end

  attributes do
    uuid_primary_key :id
    attribute :email, :string, public?: true
  end

  relationships do
    belongs_to :tenant, Hidra.Fixtures.Tenancy.Tenant, public?: true
  end

  actions do
    defaults [:read, :destroy, create: [:email], update: [:email]]
  end

  policies do
    policy action_type(:create) do
      authorize_if Hidra.Tenancy.Checks.ActorTenant
    end

    policy action_type([:read, :update, :destroy]) do
      authorize_if expr(is_nil(^actor(:tenant_id)))
      authorize_if expr(tenant_id == ^actor(:tenant_id))
    end
  end
end

defmodule Hidra.Fixtures.Tenancy.Bad.Open do
  @moduledoc false
  use Ash.Resource, domain: Hidra.Fixtures.Tenancy.Bad, data_layer: Ash.DataLayer.Ets

  multitenancy do
    strategy :attribute
    attribute :tenant_id
    global? true
  end

  attributes do
    uuid_primary_key :id
    attribute :tenant_id, :uuid
  end

  actions do
    defaults [:read]
  end
end

defmodule Hidra.Fixtures.Tenancy do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Tenancy.Tenant
    resource Hidra.Fixtures.Tenancy.Note
    resource Hidra.Fixtures.Tenancy.Plan
    resource Hidra.Fixtures.Tenancy.Unit
    resource Hidra.Fixtures.Tenancy.Report
    resource Hidra.Fixtures.Tenancy.Member
  end
end

defmodule Hidra.Fixtures.Tenancy.Bad.Loose do
  @moduledoc false
  use Ash.Resource, domain: Hidra.Fixtures.Tenancy.Bad, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
  end

  actions do
    defaults [:read]
  end
end

defmodule Hidra.Fixtures.Tenancy.Bad.Shared do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.Tenancy.Bad,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  multitenancy do
    strategy :attribute
    attribute :tenant_id
  end

  attributes do
    uuid_primary_key :id
    attribute :tenant_id, :uuid
    attribute :code, :string, public?: true
  end

  identities do
    identity :unique_code, [:code], all_tenants?: true, pre_check?: true
  end

  actions do
    defaults [:read]

    read :everywhere do
      multitenancy :bypass
    end

    action :recalculate, :integer do
      run fn _input, _context -> {:ok, 0} end
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if always()
    end
  end
end

defmodule Hidra.Fixtures.Tenancy.Bad do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Tenancy.Bad.Loose
    resource Hidra.Fixtures.Tenancy.Bad.Open
    resource Hidra.Fixtures.Tenancy.Bad.Shared
  end
end
