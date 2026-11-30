defmodule Mix.Tasks.Hidra.Admin.InstallTest do
  use ExUnit.Case, async: false

  import Igniter.Test

  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    # Como num projeto Phoenix: com test/support, o Igniter espera elixirc_paths já declarado.
    def project do
      [
        app: :test,
        version: "0.1.0",
        elixir: "~> 1.18",
        elixirc_paths: elixirc_paths(Mix.env()),
        deps: deps()
      ]
    end

    def application, do: [extra_applications: [:logger]]

    defp elixirc_paths(:test), do: ["lib", "test/support"]
    defp elixirc_paths(_), do: ["lib"]

    defp deps do
      [
        {:ash, "~> 3.0"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  @router """
  defmodule TestWeb.Router do
    use TestWeb, :router

    pipeline :browser do
      plug :accepts, ["html"]
    end

    scope "/", TestWeb do
      pipe_through :browser
    end
  end
  """

  @live_user_auth """
  defmodule TestWeb.LiveUserAuth do
    def on_mount(:live_user_required, _params, _session, socket), do: {:cont, socket}
  end
  """

  @conn_case """
  defmodule TestWeb.ConnCase do
  end
  """

  @css ~s|@import "tailwindcss" source(none);\n@plugin "../vendor/heroicons";\n|

  @files %{
    "mix.exs" => @mix_exs,
    "lib/test_web/router.ex" => @router,
    "lib/test_web/live_user_auth.ex" => @live_user_auth,
    "test/support/conn_case.ex" => @conn_case,
    "assets/css/app.css" => @css
  }

  # O hidra.install chama o hidra.admin.install quando há LiveUserAuth.
  defp install,
    do: test_project(files: @files) |> Igniter.compose_task("hidra.install", ["--yes"])

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  test "o hidra.install gera shell, menu, painel, saída sem acesso, tokens, rotas e teste" do
    igniter = install()
    assert igniter.issues == []

    igniter
    |> assert_creates("lib/test_web/admin/components.ex")
    |> assert_creates("lib/test_web/admin/nav.ex")
    |> assert_creates("lib/test_web/admin/dashboard_live.ex")
    |> assert_creates("lib/test_web/admin/no_access_live.ex")
    |> assert_creates("assets/css/admin.css")
    |> assert_creates("test/test_web/admin/dashboard_live_test.exs")

    css = content(igniter, "assets/css/app.css")
    assert css =~ ~s|@import "tailwindcss" source(none);\n@import "./admin.css";|

    router = content(igniter, "lib/test_web/router.ex")
    assert router =~ ~s|scope "/admin", TestWeb.Admin|
    assert router =~ ":hidra_admin"
    assert router =~ ~s|{:require_permission, :admin_access, "/admin/sem-acesso"}|
    assert router =~ "{TestWeb.LiveUserAuth, :live_user_required}"

    assert content(igniter, "lib/test/access/permission.ex") =~
             ~s(admin_access: "Acessar o admin")

    assert content(igniter, "config/config.exs") =~ "web_permissions: [:admin_access]"

    igniter
    |> assert_creates("lib/test_web/admin/role_live/index.ex")
    |> assert_creates("lib/test_web/admin/role_live/form.ex")
    |> assert_creates("lib/test_web/admin/account_live/index.ex")
    |> assert_creates("test/test_web/admin/access_screens_test.exs")
    |> assert_creates("lib/test_web/admin/realms.ex")

    assert router =~ "RoleLive.Form, :edit"
    assert router =~ "AccountLive.Index, :index"

    nav = content(igniter, "lib/test_web/admin/nav.ex")

    assert String.replace(nav, ~r/\s+/, " ") =~
             ~s(label: "Perfis de acesso", path: "/admin/roles", permission: :roles_manage)

    assert nav =~ ~s(path: "/admin/accounts", permission: :users_read, group: "Acesso")

    access = content(igniter, "lib/test/access.ex")
    assert access =~ "AshPhoenix"
    assert access =~ "list_roles"
    assert content(igniter, "lib/test/accounts.ex") =~ "assign_user_role"

    role = content(igniter, "lib/test/access/role.ex")
    assert role =~ "attribute :key, :string" or role =~ "attribute(:key, :string"
  end

  test "sem ash_authentication_phoenix, diz o que instalar" do
    igniter =
      test_project(files: %{"mix.exs" => @mix_exs, "lib/test_web/router.ex" => @router})
      |> Igniter.compose_task("hidra.install", ["--yes"])
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.admin.install", [])

    assert [issue] = igniter.issues
    assert issue =~ "TestWeb.LiveUserAuth não existe"
    assert issue =~ "mix igniter.install ash_authentication_phoenix"
  end

  test "rodar de novo não muda nada" do
    install()
    |> apply_igniter!()
    |> Igniter.compose_task("hidra.admin.install", [])
    |> assert_unchanged()
  end

  describe "hidra.gen.admin" do
    @fixture "Hidra.Fixtures.Admin.Invitation"

    # O domain do fixture entra no projeto para o `ash.extend ... AshPhoenix` ter o que editar.
    defp admin_project do
      test_project(
        files:
          Map.put(
            @files,
            "lib/hidra/fixtures/admin.ex",
            File.read!("test/support/admin_fixtures.ex")
          )
      )
      |> Igniter.compose_task("hidra.install", ["--yes"])
      |> apply_igniter!()
    end

    test "gera index, show e form, rotas, item do menu e teste" do
      igniter =
        Igniter.compose_task(admin_project(), "hidra.gen.admin", [@fixture, "--nav", "Convites"])

      assert igniter.issues == []

      igniter
      |> assert_creates("lib/test_web/admin/invitation_live/index.ex")
      |> assert_creates("lib/test_web/admin/invitation_live/show.ex")
      |> assert_creates("lib/test_web/admin/invitation_live/form.ex")
      |> assert_creates("test/test_web/admin/invitation_live_test.exs")

      index = content(igniter, "lib/test_web/admin/invitation_live/index.ex")
      assert index =~ ~s|{:require_permission, :users_read, "/admin"}|
      assert index =~ "Admin.list_invitations!("
      assert index =~ "Admin.can_create_invitation?(@current_scope)"
      assert index =~ ~s|label="Email"|
      refute index =~ "token"

      form = content(igniter, "lib/test_web/admin/invitation_live/form.ex")
      assert form =~ "Admin.form_to_create_invitation(scope: scope)"
      assert form =~ ~s|:if={@live_action == :new}|
      assert form =~ ~s|type="select"|

      router = content(igniter, "lib/test_web/router.ex")

      assert router =~ ~s|live("/invitations", InvitationLive.Index, :index)| or
               router =~ ~s|live "/invitations", InvitationLive.Index, :index|

      assert router =~ "InvitationLive.Form, :edit"

      nav = content(igniter, "lib/test_web/admin/nav.ex")
      assert nav =~ ~s|label: "Convites", path: "/admin/invitations", permission: :users_read|

      assert content(igniter, "lib/hidra/fixtures/admin.ex") =~ "AshPhoenix"
    end

    test "resource auditado ganha o histórico no detalhe" do
      igniter =
        Igniter.compose_task(admin_project(), "hidra.gen.admin", [
          "Hidra.Fixtures.Admin.Note",
          "--labels",
          "body:Texto"
        ])

      assert igniter.issues == []

      show = content(igniter, "lib/test_web/admin/note_live/show.ex")
      assert show =~ "load: [paper_trail_versions: [:user]]"
      assert show =~ "Histórico"
      assert show =~ "UI.changes(version.changes, labels())"
      assert show =~ ~s(%{"body" => "Texto"})
      assert show =~ "UI.event(version.version_action_type)"
    end

    test "rodar de novo não muda nada" do
      admin_project()
      |> Igniter.compose_task("hidra.gen.admin", [@fixture])
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.admin", [@fixture])
      |> assert_unchanged()
    end

    test "diz o que falta: code interface, página desconhecida, shell" do
      igniter =
        Igniter.compose_task(admin_project(), "hidra.gen.admin", ["Hidra.Fixtures.Rbac.User"])

      assert [issue] = igniter.issues
      assert issue =~ ":list_users"
      assert issue =~ "define"

      igniter =
        Igniter.compose_task(admin_project(), "hidra.gen.admin", [
          @fixture,
          "--pages",
          "index,lista"
        ])

      assert [issue] = igniter.issues
      assert issue =~ "Página desconhecida: lista"

      igniter =
        test_project(files: %{"mix.exs" => @mix_exs, "lib/test_web/router.ex" => @router})
        |> Igniter.compose_task("hidra.gen.admin", [@fixture])

      assert [issue] = igniter.issues
      assert issue =~ "mix hidra.admin.install"
    end
  end
end
