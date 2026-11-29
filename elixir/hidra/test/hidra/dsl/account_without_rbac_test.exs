defmodule Hidra.Dsl.AccountWithoutRbacTest do
  @moduledoc "Conta sem o módulo rbac (ADR 0021): realm, status e perfil, sem papel."
  use ExUnit.Case, async: true

  alias Ash.Resource.Info
  alias Hidra.Fixtures.AccountsOnly.User

  test "sem role_resource: realm, status e perfil, sem papel nem assign_role" do
    assert Info.attribute(User, :realm)
    assert Info.attribute(User, :status)
    assert Info.relationship(User, :backoffice_profile)
    refute Info.relationship(User, :role)
    refute Info.action(User, :assign_role)
  end

  test "default_role sem role_resource é erro de DSL com a correção" do
    assert_raise Spark.Error.DslError, ~r/precisa de `role_resource`.*hidra.rbac.install/s, fn ->
      defmodule BadUser do
        @moduledoc false
        use Ash.Resource,
          domain: Hidra.Fixtures.AccountsOnly,
          data_layer: Ash.DataLayer.Ets,
          extensions: [Hidra.Dsl.Account],
          validate_domain_inclusion?: false

        account do
          default_role :member
          profile :backoffice, Hidra.Fixtures.AccountsOnly.Profile
        end

        attributes do
          uuid_primary_key :id
        end
      end
    end
  end

  test "role_resource sem o módulo rbac é erro de DSL com a correção" do
    assert_raise Spark.Error.DslError, ~r/precisa do módulo rbac.*hidra.rbac.install/s, fn ->
      defmodule RoleWithoutRbac do
        @moduledoc false
        use Ash.Resource,
          domain: Hidra.Fixtures.AccountsOnly,
          data_layer: Ash.DataLayer.Ets,
          extensions: [Hidra.Dsl.Account],
          validate_domain_inclusion?: false

        account do
          role_resource Hidra.Fixtures.Rbac.Role
          profile :backoffice, Hidra.Fixtures.AccountsOnly.Profile
        end

        attributes do
          uuid_primary_key :id
        end
      end
    end
  end
end
