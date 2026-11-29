# Conta sem o módulo rbac (ADR 0021).
defmodule Hidra.Fixtures.AccountsOnly.Profile do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.AccountsOnly,
    data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
  end

  relationships do
    belongs_to :user, Hidra.Fixtures.AccountsOnly.User, allow_nil?: false
  end

  actions do
    defaults [:read, create: []]
  end
end

defmodule Hidra.Fixtures.AccountsOnly.User do
  @moduledoc false
  use Ash.Resource,
    domain: Hidra.Fixtures.AccountsOnly,
    data_layer: Ash.DataLayer.Ets,
    extensions: [Hidra.Dsl.Account]

  account do
    profile :backoffice, Hidra.Fixtures.AccountsOnly.Profile
  end

  attributes do
    uuid_primary_key :id
  end

  actions do
    defaults [:read, create: [:realm]]
  end
end

defmodule Hidra.Fixtures.AccountsOnly do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.AccountsOnly.Profile
    resource Hidra.Fixtures.AccountsOnly.User
  end
end
