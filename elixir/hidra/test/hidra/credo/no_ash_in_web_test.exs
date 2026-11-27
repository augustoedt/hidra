defmodule Hidra.Credo.Check.NoAshInWebTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.NoAshInWeb

  @web "lib/meu_app_web/live/user_live.ex"

  test "acusa Ash.read! e Ash.Query na web" do
    """
    defmodule MeuAppWeb.UserLive do
      require Ash.Query

      def mount(_params, _session, socket) do
        users =
          MeuApp.Accounts.User
          |> Ash.Query.filter(status == :published)
          |> Ash.read!(actor: socket.assigns.current_user)

        {:ok, socket}
      end
    end
    """
    |> to_source_file(@web)
    |> run_check(NoAshInWeb)
    |> assert_issues(fn issues ->
      assert Enum.map(issues, & &1.trigger) == ["Ash.Query.filter", "Ash.read!"]
      assert Enum.all?(issues, &String.starts_with?(&1.message, "[ash/no-ash-in-web]"))
    end)
  end

  test "resolve aliases" do
    """
    defmodule MeuAppWeb.UserLive do
      alias Ash.Query, as: Q
      alias Ash.{Changeset}

      def a(r), do: Q.sort(r, :name)
      def b(r), do: Changeset.for_create(r, :create, %{})
    end
    """
    |> to_source_file(@web)
    |> run_check(NoAshInWeb)
    |> assert_issues(fn issues ->
      assert Enum.map(issues, & &1.trigger) == ["Ash.Query.sort", "Ash.Changeset.for_create"]
    end)
  end

  test "acusa captura de função" do
    """
    defmodule MeuAppWeb.UserController do
      def index(conn, _), do: Enum.map([], &Ash.load!(&1, :x))
    end
    """
    |> to_source_file("lib/meu_app_web/controllers/user_controller.ex")
    |> run_check(NoAshInWeb)
    |> assert_issue()
  end

  test "permite code interface, AshPhoenix e structs de erro" do
    """
    defmodule MeuAppWeb.UserLive do
      def mount(_params, _session, socket) do
        users = MeuApp.Accounts.list_users!(actor: socket.assigns.current_user)
        form = AshPhoenix.Form.for_create(MeuApp.Accounts.User, :create)
        _ = Ash.Resource.Info.attributes(MeuApp.Accounts.User)
        {:ok, socket}
      end

      def handle_error(%Ash.Error.Forbidden{}), do: :forbidden
    end
    """
    |> to_source_file(@web)
    |> run_check(NoAshInWeb)
    |> refute_issues()
  end

  test "ignora arquivos fora da web" do
    "defmodule MeuApp.Accounts.Changes.X do\n  def x(r), do: Ash.read!(r)\nend\n"
    |> to_source_file("lib/meu_app/accounts/changes/x.ex")
    |> run_check(NoAshInWeb)
    |> refute_issues()
  end

  test "ignora testes" do
    "defmodule MeuAppWeb.UserLiveTest do\n  def x(r), do: Ash.read!(r)\nend\n"
    |> to_source_file("test/meu_app_web/live/user_live_test.exs")
    |> run_check(NoAshInWeb)
    |> refute_issues()
  end
end
