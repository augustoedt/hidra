defmodule Hidra.Fixtures.Admin.Invitation do
  @moduledoc false
  use Hidra.Resource,
    domain: Hidra.Fixtures.Admin,
    data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key :id
    attribute :email, :string, allow_nil?: false, public?: true
    attribute :status, :atom, constraints: [one_of: [:pending, :accepted]], public?: true
    attribute :note, :string, public?: true
    attribute :token, :string, sensitive?: true, public?: true
    timestamps()
  end

  actions do
    defaults [:destroy, create: [:email, :note, :token], update: [:note, :status]]

    read :read do
      primary? true
      pagination offset?: true, required?: false, default_limit: 25
    end
  end

  permissions do
    realm :internal
    action :read, :users_read
    action [:create, :update, :destroy], :users_manage
  end
end

defmodule Hidra.Fixtures.Admin do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource Hidra.Fixtures.Admin.Invitation do
      define :list_invitations, action: :read
      define :get_invitation, action: :read, get_by: [:id]
      define :create_invitation, action: :create
      define :update_invitation, action: :update
      define :destroy_invitation, action: :destroy
    end
  end
end
