defmodule HidraNew.ServicoIntegrationTest do
  @moduledoc """
  Cenário "serviço" (`--with accounts,api`: só API e autenticação, sem RBAC nem admin). Roda o
  `mix hidra.new` de verdade, com o Hidra deste checkout, o Postgres pelo `docker compose`
  numa porta livre e o `hidra.check` no fim. Derruba o container e apaga o volume ao terminar.

      mix test --include docker

  Precisa dos archives `igniter_new` e `phx_new` e do Docker rodando.
  """

  use ExUnit.Case, async: false

  @moduletag :docker
  @moduletag timeout: 2_400_000

  @hidra Path.expand("../../../hidra", __DIR__)
  @root Path.expand("../../tmp/integration_servico/servico", __DIR__)
  @port "55494"

  setup_all do
    File.rm_rf!(Path.dirname(@root))
    File.mkdir_p!(Path.dirname(@root))

    on_exit(fn ->
      System.cmd("docker", ["compose", "down", "-v"], cd: @root, stderr_to_stdout: true)
    end)

    {out, status} =
      System.cmd(
        "mix",
        [
          "hidra.new",
          @root,
          "--hidra-path",
          @hidra,
          "--db-port",
          @port,
          "--with",
          "accounts,api,typescript"
        ],
        cd: Path.expand("../..", __DIR__),
        stderr_to_stdout: true
      )

    %{out: out, status: status}
  end

  test "serviço: só accounts e api, termina passando no hidra.check", %{out: out, status: status} do
    assert status == 0, out
    result = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()

    assert result["ok"]
    assert "hidra.check" in result["steps"]

    for file <-
          ~w(AGENTS.md docs/checkpoints/project-state.md docker-compose.yml api/mix.exs api/priv/openapi.json),
        do: assert(File.exists?(Path.join(@root, file)), file)

    assert result["modules"] == ["accounts", "api", "typescript"]
    refute File.exists?(Path.join(@root, "api/lib/servico/access.ex"))
    refute File.exists?(Path.join(@root, "api/lib/servico_web/admin"))

    [_, modules] =
      Regex.run(~r/modules: \[([^\]]*)\]/, File.read!(Path.join(@root, "api/config/config.exs")))

    # Cada instalador acrescenta o seu módulo quando roda: a ordem não importa.
    assert modules |> String.split(", ") |> Enum.sort() == ~w(:accounts :api :typescript)

    assert File.read!(Path.join(@root, "api/lib/servico.ex")) =~ "use Boundary"
    {log, 0} = System.cmd("git", ["log", "--oneline"], cd: @root)
    assert log =~ "Projeto criado pelo mix hidra.new"
  end

  test "API utilizável: login com token e resource exposto com --api, no Postgres" do
    api = Path.join(@root, "api")

    assert File.read!(Path.join(api, "lib/servico_web/router.ex")) =~
             ~s(forward "/auth", ServicoWeb.ApiAuth)

    for args <- [
          ~w(hidra.gen.resource Blog.Post --attrs title:string:required --api --rpc --yes),
          ~w(ash.codegen add_posts),
          ~w(hidra.openapi),
          ~w(ash_typescript.codegen)
        ] do
      {out, status} = System.cmd("mix", args, cd: api, stderr_to_stdout: true)
      assert status == 0, "mix #{Enum.join(args, " ")}\n#{out}"
    end

    paths =
      api
      |> Path.join("priv/openapi.json")
      |> File.read!()
      |> JSON.decode!()
      |> Map.fetch!("paths")

    assert Map.has_key?(paths, "/posts")

    # Cliente TypeScript (ash_typescript): funções por action, pelo HTTP e pelo Channel.
    ts = File.read!(Path.join(api, "priv/typescript/ash_rpc.ts"))
    assert ts =~ "export async function createPost"
    assert ts =~ "export async function listPostsChannel"

    assert File.read!(Path.join(api, "lib/servico_web/user_socket.ex")) =~
             "Token.user(:servico, token)"

    # Roda os testes gerados (login pela API e as rotas do post) e todas as regras.
    {out, status} =
      System.cmd("mix", ["hidra.check", "--format", "json"], cd: api, stderr_to_stdout: true)

    assert status == 0, out

    assert File.read!(Path.join(api, "test/servico_web/api_auth_test.exs")) =~
             "o login pela API devolve o token"
  end

  test "rodar o hidra.check de novo continua passando" do
    {out, status} =
      System.cmd("mix", ["hidra.check", "--format", "json"],
        cd: Path.join(@root, "api"),
        stderr_to_stdout: true
      )

    assert status == 0, out
  end
end
