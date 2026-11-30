defmodule Hidra.TenantCredoChecksTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.{IsolationTested, NoTenantFromParams}

  describe "tenant/no-tenant-from-params" do
    test "acusa tenant: e set_tenant na web" do
      """
      defmodule MeuAppWeb.PostLive do
        def mount(params, _session, socket) do
          posts = MeuApp.Blog.list_posts!(tenant: params["tenant_id"])
          query = Ash.Query.set_tenant(MeuApp.Blog.Post, params["t"])
          {:ok, assign(socket, posts: posts, query: query)}
        end
      end
      """
      |> to_source_file("lib/meu_app_web/live/post_live.ex")
      |> run_check(NoTenantFromParams)
      |> assert_issues(fn issues ->
        assert length(issues) == 2
        assert Enum.all?(issues, &(&1.message =~ "[tenant/no-tenant-from-params]"))
      end)
    end

    test "scope é o caminho certo, e fora da web não acusa" do
      """
      defmodule MeuAppWeb.PostLive do
        def mount(_params, _session, socket),
          do: {:ok, assign(socket, posts: MeuApp.Blog.list_posts!(scope: socket.assigns.current_scope))}
      end
      """
      |> to_source_file("lib/meu_app_web/live/post_live.ex")
      |> run_check(NoTenantFromParams)
      |> refute_issues()

      "defmodule MeuApp.Jobs do\n  def run(t), do: MeuApp.Blog.list_posts!(tenant: t)\nend\n"
      |> to_source_file("lib/meu_app/jobs.ex")
      |> run_check(NoTenantFromParams)
      |> refute_issues()
    end
  end

  describe "tenant/isolation-tested" do
    @resource """
    defmodule MeuApp.Blog.Post do
      use Ash.Resource

      multitenancy do
        strategy :attribute
        attribute :tenant_id
      end
    end
    """

    setup do
      dir = Path.join(System.tmp_dir!(), "hidra_isolation_#{System.unique_integer([:positive])}")
      File.mkdir_p!(Path.join(dir, "test/meu_app/blog"))
      on_exit(fn -> File.rm_rf!(dir) end)
      %{dir: dir}
    end

    test "acusa resource de tenant sem o teste de isolamento", %{dir: dir} do
      @resource
      |> to_source_file(Path.join(dir, "lib/meu_app/blog/post.ex"))
      |> run_check(IsolationTested)
      |> assert_issue(&assert(&1.message =~ "test/meu_app/blog/post_test.exs"))
    end

    test "passa com o teste gerado", %{dir: dir} do
      File.write!(
        Path.join(dir, "test/meu_app/blog/post_test.exs"),
        ~s(describe "isolamento entre tenants" do\nend\n)
      )

      @resource
      |> to_source_file(Path.join(dir, "lib/meu_app/blog/post.ex"))
      |> run_check(IsolationTested)
      |> refute_issues()
    end

    test "global? true (conta, papel) não é cobrado", %{dir: dir} do
      String.replace(@resource, "attribute :tenant_id", "attribute :tenant_id\n    global? true")
      |> to_source_file(Path.join(dir, "lib/meu_app/blog/post.ex"))
      |> run_check(IsolationTested)
      |> refute_issues()
    end
  end
end
