defmodule Hidra.Credo.StructChecksTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.{
    DomainWired,
    KnownModuleKind,
    NoEctoSchema,
    NoRepoOutsideAsh,
    ResourceHasAccessTest
  }

  setup do
    root = Path.join(System.tmp_dir!(), "hidra_struct_#{System.unique_integer([:positive])}")
    File.mkdir_p!(Path.join(root, "config"))
    File.mkdir_p!(Path.join(root, "test/meu_app/blog"))

    File.write!(
      Path.join(root, "config/config.exs"),
      "import Config\nconfig :meu_app, ash_domains: [MeuApp.Accounts]\n"
    )

    File.mkdir_p!(Path.join(root, "lib/meu_app"))

    File.write!(
      Path.join(root, "mix.exs"),
      "defmodule MeuApp.MixProject do\n  def project, do: [app: :meu_app]\nend\n"
    )

    on_exit(fn -> File.rm_rf!(root) end)
    %{root: root}
  end

  defp file(root, path), do: Path.join(root, path)

  describe "struct/no-ecto-schema" do
    test "acusa schema Ecto; fora de app Ash não acusa", %{root: root} do
      source =
        "defmodule MeuApp.Blog.Post do\n  use Ecto.Schema\n  schema \"posts\" do\n  end\nend\n"

      source
      |> to_source_file(file(root, "lib/meu_app/blog/post.ex"))
      |> run_check(NoEctoSchema)
      |> assert_issue(&assert(&1.message =~ "[struct/no-ecto-schema]"))

      File.write!(file(root, "config/config.exs"), "import Config\n")

      source
      |> to_source_file(file(root, "lib/meu_app/blog/post.ex"))
      |> run_check(NoEctoSchema)
      |> refute_issues()
    end
  end

  test "biblioteca (pasta de lib diferente do app) fica de fora", %{root: root} do
    File.write!(
      Path.join(root, "mix.exs"),
      "defmodule X.MixProject do\n  def project, do: [app: :outra_lib]\nend\n"
    )

    "defmodule MeuApp.Blog.PostService do\n  def publish(post), do: post\nend\n"
    |> to_source_file(file(root, "lib/meu_app/blog/post_service.ex"))
    |> run_check(KnownModuleKind)
    |> refute_issues()
  end

  describe "struct/no-repo-outside-ash" do
    test "acusa Repo e Ecto.Query no negócio", %{root: root} do
      """
      defmodule MeuApp.Blog.Publisher do
        import Ecto.Query
        def run(post), do: MeuApp.Repo.update!(post)
      end
      """
      |> to_source_file(file(root, "lib/meu_app/blog/publisher.ex"))
      |> run_check(NoRepoOutsideAsh)
      |> assert_issues(&assert(length(&1) == 2))
    end

    test "o próprio repo não é acusado", %{root: root} do
      "defmodule MeuApp.Repo do\n  use AshPostgres.Repo, otp_app: :meu_app\nend\n"
      |> to_source_file(file(root, "lib/meu_app/repo.ex"))
      |> run_check(NoRepoOutsideAsh)
      |> refute_issues()
    end
  end

  describe "struct/known-module-kind" do
    test "acusa um service solto", %{root: root} do
      "defmodule MeuApp.Blog.PostService do\n  def publish(post), do: post\nend\n"
      |> to_source_file(file(root, "lib/meu_app/blog/post_service.ex"))
      |> run_check(KnownModuleKind)
      |> assert_issue(&assert(&1.message =~ "[struct/known-module-kind]"))
    end

    test "tipos do Ash, infraestrutura e módulo com ADR passam", %{root: root} do
      for {path, source} <- [
            {"lib/meu_app/blog/changes/publish.ex",
             "defmodule MeuApp.Blog.Changes.Publish do\n  use Ash.Resource.Change\nend\n"},
            {"lib/meu_app/repo.ex",
             "defmodule MeuApp.Repo do\n  use AshPostgres.Repo, otp_app: :meu_app\nend\n"},
            {"lib/meu_app/hammer.ex",
             "defmodule MeuApp.Hammer do\n  use Hammer, backend: :ets\nend\n"},
            {"lib/meu_app/scope.ex",
             "defmodule MeuApp.Scope do\n  defstruct [:user]\n  defimpl Ash.Scope.ToOpts do\n  end\nend\n"},
            {"lib/meu_app/blog/slug.ex",
             "defmodule MeuApp.Blog.Slug do\n  @moduledoc \"Slug (ADR-0004: função pura usada por várias changes).\"\n  def make(t), do: t\nend\n"}
          ] do
        source
        |> to_source_file(file(root, path))
        |> run_check(KnownModuleKind)
        |> refute_issues()
      end
    end
  end

  describe "struct/resource-has-access-test" do
    @resource "defmodule MeuApp.Blog.Post do\n  use Ash.Resource, domain: MeuApp.Blog\nend\n"

    test "acusa resource que nenhum teste cita", %{root: root} do
      @resource
      |> to_source_file(file(root, "lib/meu_app/blog/post.ex"))
      |> run_check(ResourceHasAccessTest)
      |> assert_issue(&assert(&1.message =~ "test/meu_app/blog/post_test.exs"))
    end

    test "passa quando um teste cita o resource", %{root: root} do
      File.write!(file(root, "test/meu_app/blog/post_test.exs"), "alias MeuApp.Blog.Post\n")

      @resource
      |> to_source_file(file(root, "lib/meu_app/blog/post.ex"))
      |> run_check(ResourceHasAccessTest)
      |> refute_issues()
    end
  end

  describe "struct/domain-wired" do
    test "acusa domain fora do ash_domains e das exports", %{root: root} do
      File.write!(
        file(root, "lib/meu_app.ex"),
        "defmodule MeuApp do\n  use Boundary, exports: [Accounts]\nend\n"
      )

      "defmodule MeuApp.Blog do\n  use Ash.Domain\nend\n"
      |> to_source_file(file(root, "lib/meu_app/blog.ex"))
      |> run_check(DomainWired)
      |> assert_issue(fn issue ->
        assert issue.message =~ ":ash_domains"
        assert issue.message =~ "exports do Boundary"
      end)
    end

    test "domain registrado passa", %{root: root} do
      File.write!(
        file(root, "lib/meu_app.ex"),
        "defmodule MeuApp do\n  use Boundary, exports: [Accounts]\nend\n"
      )

      "defmodule MeuApp.Accounts do\n  use Ash.Domain\nend\n"
      |> to_source_file(file(root, "lib/meu_app/accounts.ex"))
      |> run_check(DomainWired)
      |> refute_issues()
    end
  end
end
