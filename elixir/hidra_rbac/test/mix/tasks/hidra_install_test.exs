defmodule Mix.Tasks.Hidra.InstallTest do
  use ExUnit.Case, async: false

  import Igniter.Test

  alias Mix.Tasks.Hidra.Install

  # O projeto de teste já declara um SAT solver: sem ele, o instalador do Ash tentaria baixar
  # dependências, o que o modo de teste do Igniter não permite.
  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    def project, do: [app: :test, version: "0.1.0", elixir: "~> 1.18", deps: deps()]
    def application, do: [extra_applications: [:logger]]

    defp deps do
      [
        {:ash, "~> 3.0"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  defp install(argv \\ ["--yes"]) do
    test_project(files: %{"mix.exs" => @mix_exs})
    |> Igniter.compose_task("hidra.install", argv)
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  test "gera Access, Scope, perfis e as configs do Hidra" do
    igniter = install()
    assert igniter.issues == []

    igniter
    |> assert_creates("lib/test/access/permission.ex")
    |> assert_creates("lib/test/access/role.ex")
    |> assert_creates("lib/test/access/seeds.ex")
    |> assert_creates("lib/test/scope.ex")
    |> assert_creates("lib/test/accounts/backoffice_profile.ex")
    |> assert_creates("lib/test/accounts/product_profile.ex")

    config = content(igniter, "config/config.exs")
    assert config =~ "permission_catalog: Test.Access.Permission"
    assert config =~ "realms: [:backoffice, :product]"
    assert config =~ "base_resources: [Hidra.Resource]"
    assert config =~ "no_filter_static_forbidden_reads?: false"
    assert config =~ "redact_sensitive_values_in_errors?: true"

    test_file = content(igniter, "test/test/access_test.exs")

    for name <- ~w(cobertura escalada revogação em\ uso) do
      assert test_file =~ name
    end
  end

  test "o User ganha account, permissions e as actions de login como internal" do
    user = install() |> content("lib/test/accounts/user.ex")

    assert user =~ "Hidra.Dsl.Account"
    assert user =~ "Hidra.Dsl.Permissions"
    assert user =~ "role_resource(Test.Access.Role)" or user =~ "role_resource Test.Access.Role"

    [_, permissions] = Regex.run(~r/permissions do(.*?)\n  end/s, user)
    assert permissions =~ ":read"
    assert permissions =~ ":assign_role"

    for action <- ~w(sign_in_with_password register_with_password get_by_subject) do
      assert permissions =~ ":#{action}", "#{action} fora do bloco permissions"
    end

    assert permissions =~ "internal"
    assert permissions =~ ~r/own\(?\s*\[:change_password\]/

    profile = install() |> content("lib/test/accounts/product_profile.ex")
    assert profile =~ ~r/own\(?\s*\[:read, :update\], via: :user/
  end

  test "o auto-cadastro cria a conta no realm product, com perfil" do
    user = install() |> content("lib/test/accounts/user.ex")
    assert user =~ "set_attribute(:realm, :product)"
    assert user =~ "Hidra.Account.Changes.ManageProfile"
  end

  test "--auth password,google: estratégia, UserIdentity, register_with_google como internal" do
    igniter = install(["--auth", "password,google", "--yes"])
    assert igniter.issues == []

    igniter = assert_creates(igniter, "lib/test/accounts/user_identity.ex")
    user = content(igniter, "lib/test/accounts/user.ex")

    assert user =~ "google do"

    assert user =~ "identity_resource(Test.Accounts.UserIdentity)" or
             user =~ "identity_resource Test.Accounts.UserIdentity"

    assert user =~ "create :register_with_google"

    [_, permissions] = Regex.run(~r/permissions do(.*?)\n  end/s, user)
    assert permissions =~ ":register_with_google"

    [_, hashed] = Regex.run(~r/attribute :hashed_password, :string do(.*?)end/s, user)
    assert hashed =~ ~r/allow_nil\?\(?\s*true/

    secrets = content(igniter, "lib/test/secrets.ex")
    assert secrets =~ ":google_client_id"
  end

  test "com router Phoenix, liga o Hidra.Access.Plug nas pipelines browser e api" do
    router = """
    defmodule TestWeb.Router do
      use TestWeb, :router

      pipeline :browser do
        plug :accepts, ["html"]
      end

      pipeline :api do
        plug :accepts, ["json"]
      end
    end
    """

    web = """
    defmodule TestWeb do
      def router do
        quote do
          use Phoenix.Router
        end
      end

      defmacro __using__(which) when is_atom(which), do: apply(__MODULE__, which, [])
    end
    """

    igniter =
      test_project(
        files: %{
          "mix.exs" => @mix_exs,
          "lib/test_web/router.ex" => router,
          "lib/test_web.ex" => web
        }
      )
      |> Igniter.compose_task("hidra.install", ["--yes"])

    source = content(igniter, "lib/test_web/router.ex")
    assert length(Regex.scan(~r/plug\(?Hidra.Access.Plug, scope: Test.Scope/, source)) == 2
  end

  test "--auth apple é recusado citando o CVE" do
    igniter = install(["--auth", "apple", "--yes"])
    assert [issue] = igniter.issues
    assert issue =~ "EEF-CVE-2026-117656"
  end

  # O arquivo de teste gerado é conferido no teste de integração, em disco de verdade: no modo de
  # teste, o Igniter não relê esse arquivo depois do `apply_igniter!`.
  test "rodar de novo não muda lib/ nem config/" do
    first = install()
    paths = first |> created_paths() |> Enum.filter(&String.starts_with?(&1, ["lib/", "config/"]))

    first
    |> apply_igniter!()
    |> Igniter.compose_task("hidra.install", ["--yes"])
    |> assert_unchanged(paths)
  end

  defp created_paths(igniter) do
    igniter.rewrite |> Rewrite.sources() |> Enum.map(& &1.path)
  end

  describe "--with (módulos, ADR 0021)" do
    test "só accounts: contas e perfis com policies Ash, sem papéis nem permissões" do
      igniter = install(["--with", "accounts", "--yes"])
      assert igniter.issues == []

      refute Enum.any?(
               Rewrite.sources(igniter.rewrite),
               &String.starts_with?(&1.path, "lib/test/access")
             )

      user = content(igniter, "lib/test/accounts/user.ex")
      assert user =~ "Hidra.Dsl.Account"
      refute user =~ "Hidra.Dsl.Permissions"
      refute user =~ "role_resource"

      profile = content(igniter, "lib/test/accounts/product_profile.ex")
      assert profile =~ "use Ash.Resource"
      assert profile =~ "relates_to_actor_via(:user)"
      refute profile =~ "permissions do"

      config = content(igniter, "config/config.exs")
      assert config =~ "modules: [:accounts]"
      refute config =~ "permission_catalog"
    end

    test "sem AshAuthentication.Phoenix, o link do email não usa rota verificada" do
      sender = ~S"""
      defmodule MeuApp.Accounts.User.Senders.SendPasswordResetEmail do
        use AshAuthentication.Sender
        use MeuAppWeb, :verified_routes

        def body(token), do: url(~p"/password-reset/#{token}")

        def html(token), do: "<a href=\"#{url(~p"/confirm/#{token}")}\">x</a>"
      end
      """

      fixed = Mix.Tasks.Hidra.Accounts.Install.plain_links(sender, MeuAppWeb)

      refute fixed =~ "~p"
      refute fixed =~ ":verified_routes"
      assert fixed =~ ~S|"#{MeuAppWeb.Endpoint.url()}/password-reset/#{token}"|
      assert fixed =~ "Links do email"
      assert {:ok, _} = Code.string_to_quoted(fixed)
    end

    test "rbac traz accounts e liga papel e permissões no User" do
      igniter = install(["--with", "rbac", "--yes"])
      user = content(igniter, "lib/test/accounts/user.ex")

      assert user =~ "Hidra.Dsl.Permissions"
      assert user =~ "role_resource" and user =~ "default_role"
      assert content(igniter, "config/config.exs") =~ "modules: [:accounts, :rbac]"
    end

    test "hidra.accounts.install e depois hidra.rbac.install chegam ao mesmo User" do
      user =
        test_project(files: %{"mix.exs" => @mix_exs})
        |> Igniter.compose_task("hidra.accounts.install", ["--yes"])
        |> apply_igniter!()
        |> Igniter.compose_task("hidra.rbac.install", ["--yes"])
        |> content("lib/test/accounts/user.ex")

      assert user =~ "Hidra.Dsl.Permissions"
      assert user =~ "role_resource"
    end

    test "rodar de novo sem --with mantém os módulos declarados" do
      config =
        install(["--with", "accounts", "--yes"])
        |> apply_igniter!()
        |> Igniter.compose_task("hidra.install", ["--yes"])
        |> content("config/config.exs")

      assert config =~ "modules: [:accounts]"
      refute config =~ "permission_catalog"
    end

    test "módulo desconhecido é recusado com a lista dos que existem" do
      assert [issue] = install(["--with", "accounts,blog", "--yes"]).issues
      assert issue =~ "--with não conhece blog"
      assert issue =~ "accounts, rbac"
    end

    test "--with admin sem o pacote hidra_admin diz qual pacote acrescentar" do
      assert [issue] = install(["--with", "admin", "--yes"]).issues
      assert issue =~ "O módulo admin é do pacote hidra_admin"
    end
  end
end
