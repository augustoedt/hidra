defmodule Hidra.Account.SessionTest do
  use ExUnit.Case, async: true

  alias Hidra.Account.Session

  test "a sessão traz conta, papel, permissões e tenant" do
    user = %{
      id: "u1",
      email: "ana@x.com",
      realm: :backoffice,
      status: :active,
      tenant_id: "t1",
      role: %{key: "owner", name: "Dono", permissions: [:users_read]}
    }

    session = Session.payload(user)
    assert session.user == %{id: "u1", email: "ana@x.com", realm: "backoffice", status: "active"}
    assert session.role == %{key: "owner", name: "Dono"}
    assert session.tenant == "t1"
    assert is_list(session.permissions)
  end

  test "sem papel, role nulo" do
    assert %{role: nil} =
             Session.payload(%{id: "u1", email: "a@x.com", realm: :product, status: :active})
  end
end
