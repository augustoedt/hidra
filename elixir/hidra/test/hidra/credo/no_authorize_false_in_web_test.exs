defmodule Hidra.Credo.Check.NoAuthorizeFalseInWebTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.NoAuthorizeFalseInWeb

  @web "lib/meu_app_web/live/user_live.ex"

  test "acusa authorize?: false em keyword list" do
    """
    defmodule MeuAppWeb.UserLive do
      def load(id), do: MeuApp.Accounts.get_user!(id, authorize?: false)
    end
    """
    |> to_source_file(@web)
    |> run_check(NoAuthorizeFalseInWeb)
    |> assert_issue(fn issue -> assert issue.line_no == 2 end)
  end

  test "acusa authorize?: false aninhado e como argumento solto" do
    """
    defmodule MeuAppWeb.UserLive do
      def a(id), do: MeuApp.Accounts.get_user!(id, load: [:role], opts: [authorize?: false])
      def b(opts), do: Keyword.put(opts, :authorize?, false)
    end
    """
    |> to_source_file(@web)
    |> run_check(NoAuthorizeFalseInWeb)
    |> assert_issues(fn issues -> assert Enum.map(issues, & &1.line_no) == [2, 3] end)
  end

  test "permite actor e authorize?: true" do
    """
    defmodule MeuAppWeb.UserLive do
      def a(id, actor), do: MeuApp.Accounts.get_user!(id, actor: actor)
      def b(id, actor), do: MeuApp.Accounts.get_user!(id, actor: actor, authorize?: true)
    end
    """
    |> to_source_file(@web)
    |> run_check(NoAuthorizeFalseInWeb)
    |> refute_issues()
  end

  test "ignora o domain" do
    "defmodule MeuApp.Accounts.Seed do\n  def a(id), do: get!(id, authorize?: false)\nend\n"
    |> to_source_file("lib/meu_app/accounts/seed.ex")
    |> run_check(NoAuthorizeFalseInWeb)
    |> refute_issues()
  end
end
