defmodule Hidra.Access.PermissionsTest do
  use ExUnit.Case, async: true

  test "as permissões do papel" do
    actor = %{status: :active, role: %{permissions: [:users_read]}}
    assert Hidra.Access.permissions(actor) == [:users_read]
  end

  test "quem tem permissão reservada tem todas as do catálogo, sem as reservadas" do
    owner = %{status: :active, role: %{permissions: [:internal_owner]}}
    permissions = Hidra.Access.permissions(owner)
    assert :users_read in permissions
    refute :internal_owner in permissions
    refute :system in permissions
  end

  test "conta suspensa ou sem papel não tem nenhuma" do
    assert Hidra.Access.permissions(%{status: :suspended, role: %{permissions: [:users_read]}}) ==
             []

    assert Hidra.Access.permissions(%{status: :active}) == []
  end
end
