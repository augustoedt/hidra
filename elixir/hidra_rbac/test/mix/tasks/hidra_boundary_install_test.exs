defmodule Mix.Tasks.Hidra.Boundary.InstallTest do
  use ExUnit.Case, async: false

  import Igniter.Test

  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    def project do
      [
        app: :test,
        version: "0.1.0",
        elixir: "~> 1.18",
        compilers: [:phoenix_live_view] ++ Mix.compilers(),
        deps: deps()
      ]
    end

    def application, do: [extra_applications: [:logger]]

    # Em várias linhas, como no Phoenix: o Igniter não acrescenta dep num `do: [...]` de uma linha.
    defp deps do
      [
        {:ash, "~> 3.0"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  @files %{
    "mix.exs" => @mix_exs,
    "lib/test.ex" => ~s|defmodule Test do\n  @moduledoc "App."\nend\n|,
    "lib/test_web.ex" => ~s|defmodule TestWeb do\n  @moduledoc "Web."\nend\n|
  }

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  defp compact(code), do: String.replace(code, ~r/\s+/, " ")

  defp install,
    do: test_project(files: @files) |> Igniter.compose_task("hidra.install", ["--yes"])

  test "o hidra.install liga o Boundary no app, na web, na Application e nos senders" do
    igniter = install()

    mix = content(igniter, "mix.exs")
    assert mix =~ "{:boundary,"
    assert mix =~ "compilers: [:boundary, :phoenix_live_view] ++ Mix.compilers()"

    root = content(igniter, "lib/test.ex")
    assert root =~ "use Boundary"

    for export <- ~w(Accounts Access Scope Accounts.User Access.Permission),
        do: assert(root =~ export)

    assert compact(content(igniter, "lib/test_web.ex")) =~
             "use Boundary, deps: [Test], exports: [Endpoint]"

    assert compact(content(igniter, "lib/test/application.ex")) =~
             "top_level?: true, deps: [Test, TestWeb]"

    assert content(igniter, "lib/test/accounts/user/senders/send_password_reset_email.ex") =~
             "check: [in: false, out: false]"
  end

  test "domain novo entra nas exports" do
    igniter =
      install()
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.domain", ["Invitations"])

    assert content(igniter, "lib/test.ex") =~ "Invitations"
  end

  test "rodar de novo não muda nada" do
    install()
    |> apply_igniter!()
    |> Igniter.compose_task("hidra.boundary.install", [])
    |> assert_unchanged()
  end
end
