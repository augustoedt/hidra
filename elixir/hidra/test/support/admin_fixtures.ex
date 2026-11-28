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
    realm :backoffice
    action :read, :users_read
    action [:create, :update, :destroy], :users_manage
  end
end

defmodule Hidra.Fixtures.Admin.Note do
  @moduledoc false
  use Hidra.Resource,
    domain: Hidra.Fixtures.Admin,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshPaperTrail.Resource]

  paper_trail do
    change_tracking_mode(:changes_only)
    store_action_name?(true)
    ignore_attributes([:inserted_at, :updated_at])
    sensitive_attributes(:redact)
    apply_can_read_policy?(true)
    reference_source?(false)
    belongs_to_actor(:user, Hidra.Fixtures.Rbac.User, domain: Hidra.Fixtures.Rbac)
  end

  attributes do
    uuid_primary_key :id
    attribute :body, :string, allow_nil?: false, public?: true
    attribute :secret, :string, sensitive?: true, public?: true
    timestamps()
  end

  actions do
    defaults [:destroy, create: [:body, :secret], update: [:body, :secret]]

    read :read do
      primary? true
      pagination offset?: true, required?: false, default_limit: 25
    end
  end

  permissions do
    realm :backoffice
    action :read, :users_read
    action [:create, :update, :destroy], :users_manage
  end
end

defmodule Hidra.Fixtures.Admin do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false, extensions: [AshPaperTrail.Domain]

  paper_trail do
    include_versions?(true)
  end

  resources do
    resource Hidra.Fixtures.Admin.Invitation do
      define :list_invitations, action: :read
      define :get_invitation, action: :read, get_by: [:id]
      define :create_invitation, action: :create
      define :update_invitation, action: :update
      define :destroy_invitation, action: :destroy
    end

    resource Hidra.Fixtures.Admin.Note do
      define :list_notes, action: :read
      define :get_note, action: :read, get_by: [:id]
      define :create_note, action: :create
      define :update_note, action: :update
      define :destroy_note, action: :destroy
    end
  end
end
