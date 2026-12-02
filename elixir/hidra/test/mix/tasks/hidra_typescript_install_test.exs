defmodule Mix.Tasks.Hidra.TypescriptInstallTest do
  use ExUnit.Case, async: false

  import Igniter.Test

  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    def project, do: [app: :test, version: "0.1.0", elixir: "~> 1.18", deps: deps()]

    defp deps do
      [
        {:ash, "~> 3.0"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  defp install do
    test_project(files: %{"mix.exs" => @mix_exs})
    |> Igniter.compose_task("hidra.install", ["--with", "typescript", "--yes"])
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  test "dependência, config, manifest, controller e canal pelo Hidra.Rpc" do
    igniter = install()
    assert igniter.issues == []

    assert content(igniter, "mix.exs") =~ ~s({:ash_typescript, "~> 0.19.3"})

    config = content(igniter, "config/config.exs")
    assert config =~ "manifest: Test.AshTypescriptManifest"
    assert config =~ ~s(output_file: "priv/typescript/ash_rpc.ts")
    assert config =~ "generate_phx_channel_rpc_actions: true"
    assert config =~ ~r/modules: \[[^\]]*:typescript/

    assert content(igniter, "lib/test/ash_typescript_manifest.ex") =~ "use AshTypescript.Manifest"

    controller = content(igniter, "lib/test_web/rpc_controller.ex")
    assert controller =~ "Hidra.Rpc.run(:test, conn, params)"
    refute controller =~ "AshTypescript.Rpc.run_action"

    assert content(igniter, "lib/test_web/rpc_channel.ex") =~
             "Hidra.Rpc.run(:test, socket, params)"
  end

  test "sem o accounts, o socket não tem ator" do
    socket = install() |> content("lib/test_web/user_socket.ex")
    assert socket =~ ~r/channel\(?"rpc:\*", TestWeb.RpcChannel/
    assert socket =~ "def connect(_params, socket, _connect_info), do: {:ok, socket}"
  end

  test "--rpc expõe o resource: extensão, tipo, funções no domain e o teste do RPC" do
    igniter =
      install()
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.resource", [
        "Blog.Post",
        "--attrs",
        "title:string",
        "--rpc"
      ])

    assert igniter.issues == []
    resource = content(igniter, "lib/test/blog/post.ex") |> String.replace(~r/[\s()]/, "")
    assert resource =~ "AshTypescript.Resource"
    assert resource =~ ~s(typescriptdotype_name"Post"end)

    domain = content(igniter, "lib/test/blog.ex") |> String.replace(~r/[\s()]/, "")
    assert domain =~ "AshTypescript.Rpc"
    assert domain =~ "rpc_action:list_posts,:read"
    assert domain =~ "rpc_action:get_post,:read,get_by:[:id]"
    assert domain =~ "rpc_action:create_post,:create"

    test = content(igniter, "test/test/blog/post_test.exs")
    assert test =~ ~s|describe "RPC (ash_typescript)"|
    assert test =~ "Hidra.Rpc.run(:test, conn, params)"

    again =
      igniter
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.resource", ["Blog.Post", "--rpc"])

    assert length(Regex.scan(~r/rpc_action\(?:list_posts/, content(again, "lib/test/blog.ex"))) ==
             1
  end

  test "--rpc sem o módulo typescript diz o que instalar" do
    igniter =
      test_project(files: %{"mix.exs" => @mix_exs})
      |> Igniter.compose_task("hidra.install", ["--yes"])
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.resource", ["Blog.Post", "--rpc"])

    assert [issue] = igniter.issues
    assert issue =~ "typescript"
  end

  test "rodar de novo não muda nada" do
    install()
    |> apply_igniter!()
    |> Igniter.compose_task("hidra.install", ["--with", "typescript", "--yes"])
    |> assert_unchanged()
  end
end
