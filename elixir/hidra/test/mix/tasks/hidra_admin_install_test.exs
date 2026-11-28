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

    defp deps, do: [{:ash, "~> 3.0"}, {:simple_sat, "~> 0.1"}]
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
end
