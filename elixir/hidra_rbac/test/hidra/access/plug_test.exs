defmodule Hidra.Access.PlugTest do
  use ExUnit.Case, async: true

  import Plug.Test
  import Plug.Conn

  alias Hidra.Access.{LiveAuth, Plug.RequirePermission}
  alias Hidra.Access.Plug, as: AccessPlug
  alias Hidra.Fixtures.Rbac.{Role, User}

  defmodule Scope do
    @moduledoc false
    defstruct [:current_user, :current_tenant]
  end

  @system Hidra.Access.system_actor()

  setup do
    role =
      Role
      |> Ash.Changeset.for_create(
        :seed,
        %{key: :member, realm: :backoffice, permissions: [:users_read], built_in?: true},
        actor: @system
      )
      |> Ash.create!()

    user =
      User
      |> Ash.Changeset.for_create(:create, %{email: "p@x.com", realm: :backoffice},
        actor: @system
      )
      |> Ash.create!()

    %{user: user, role: role}
  end

  defp run(user) do
    conn(:get, "/")
    |> assign(:current_user, user)
    |> AccessPlug.call(AccessPlug.init(scope: Scope))
  end

  test "papel que não pode ser lido: sem acesso e a sessão marcada como indisponível" do
    # Um registro que não é de um resource faz a leitura do papel falhar, como um banco fora.
    conn = run(%{id: Ash.UUID.generate(), status: :active})

    assert conn.assigns.current_user == nil
    assert conn.assigns.hidra_session_unavailable == true
  end

  test "conta suspensa: sem acesso, e a sessão não é marcada como indisponível", %{user: user} do
    conn = run(Ash.Seed.update!(user, %{status: :suspended}))

    assert conn.assigns.current_user == nil
    refute Map.has_key?(conn.assigns, :hidra_session_unavailable)
  end

  describe "Session.load_active/2" do
    alias Hidra.Access.Session

    test "separa conta ativa, recusa e falha de leitura do papel", %{user: user} do
      assert {:ok, %{role: %{key: "member"}}} = Session.load_active(user)
      assert {:error, :refused} = Session.load_active(nil)

      suspended = Ash.Seed.update!(user, %{status: :suspended})
      assert {:error, :refused} = Session.load_active(suspended)

      assert {:error, :unavailable} = Session.load_active(user, fn _ -> {:error, :banco_fora} end)
      assert {:error, :unavailable} = Session.load_active(user, fn _ -> raise "banco fora" end)
    end
  end

  test "carrega o papel e monta o current_scope", %{user: user} do
    conn = run(user)

    assert %{role: %{key: "member"}} = conn.assigns.current_user
    assert %Scope{current_user: %{id: id}} = conn.assigns.current_scope
    assert id == user.id
  end

  test "conta suspensa fica sem sessão", %{user: user} do
    conn = run(%{user | status: :suspended})

    assert conn.assigns.current_user == nil
    assert %Scope{current_user: nil} = conn.assigns.current_scope
  end

  test "sem usuário, o scope fica sem ator" do
    assert %Scope{current_user: nil} = run(nil).assigns.current_scope
  end

  test "RequirePermission devolve 403 com a permissão que faltou", %{user: user} do
    conn = run(user)
    denied = RequirePermission.call(conn, :users_manage)

    assert denied.halted
    assert denied.status == 403
    assert denied.resp_body == "requer a permissão users_manage"
    refute RequirePermission.call(conn, :users_read).halted
  end

  test "on_mount require_permission redireciona sem a permissão", %{user: user} do
    {:ok, user} = Hidra.Access.load_role(user)
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, current_user: user}}

    assert {:cont, _} =
             LiveAuth.on_mount({:require_permission, :users_read}, %{}, %{}, socket)

    assert {:halt, _} =
             LiveAuth.on_mount(
               {:require_permission, :users_manage},
               %{},
               %{},
               socket
             )

    assert {:halt, %{redirected: {:redirect, %{to: "/admin/sem-acesso"}}}} =
             LiveAuth.on_mount(
               {:require_permission, :users_manage, "/admin/sem-acesso"},
               %{},
               %{},
               socket
             )
  end

  test "LiveView: suspender com a tela aberta interrompe no próximo evento", %{user: user} do
    {:ok, user} = Hidra.Access.load_role(user)
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, current_user: user}}

    assert {:cont, socket} = LiveAuth.refresh(socket, Scope)
    assert socket.assigns.current_user.id == user.id

    Ash.Seed.update!(user, %{status: :suspended})

    assert {:halt, %{redirected: {:redirect, %{to: "/"}}}} = LiveAuth.refresh(socket, Scope)
  end

  test "LiveView: troca de papel vale no próximo evento", %{user: user} do
    {:ok, user} = Hidra.Access.load_role(user)
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, current_user: user}}

    Ash.Seed.update!(user.role, %{permissions: []})

    assert {:cont, socket} = LiveAuth.refresh(socket, Scope)
    refute Hidra.Access.can?(socket.assigns.current_user, :users_read)
  end

  test "permissão reservada vale como todas nos plugs e no on_mount" do
    owner = %{status: :active, role: %{permissions: [:internal_owner]}}

    assert Hidra.Access.can?(owner, :users_manage)
    refute Hidra.Access.can?(%{owner | status: :suspended}, :users_manage)
  end
end
