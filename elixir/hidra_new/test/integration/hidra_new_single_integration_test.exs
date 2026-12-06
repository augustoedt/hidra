defmodule HidraNew.SingleIntegrationTest do
  @moduledoc """
  `mix hidra.new --layout single` (ADR 0026): o Phoenix na raiz do projeto, com `AGENTS.md`,
  `docs/` e `docker-compose.yml` junto do `mix.exs`, e o front pedido em `web/` dentro dele. O
  projeto nasce passando no `hidra.check` (que roda também o check, o lint e os testes do `web/`).

      mix test --include docker test/integration/hidra_new_single_integration_test.exs

  Precisa do Docker, do Bun e dos archives `igniter_new` e `phx_new`.
  """

  use ExUnit.Case, async: false

  @moduletag :docker
  @moduletag timeout: 2_400_000

  @hidra Path.expand("../../../hidra", __DIR__)
  @root Path.expand("../../tmp/integration_single/meu_app", __DIR__)
  @port "55497"

  setup_all do
    File.rm_rf!(Path.dirname(@root))
    File.mkdir_p!(Path.dirname(@root))

    on_exit(fn ->
      System.cmd("docker", ["compose", "down", "-v"], cd: @root, stderr_to_stdout: true)
    end)

    {out, status} =
      System.cmd(
        "mix",
        ~w(hidra.new #{@root} --hidra-path #{@hidra} --db-port #{@port} --layout single
           --with accounts,rbac,admin,api,typescript --front-mode bff --ui tailwind),
        cd: Path.expand("../..", __DIR__),
        stderr_to_stdout: true
      )

    %{out: out, status: status}
  end

  test "o Phoenix na raiz, o web/ dentro dele, e o projeto passa no hidra.check", %{
    out: out,
    status: status
  } do
    assert status == 0, out
    result = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()

    assert result["layout"] == "single"
    assert "hidra.check" in result["steps"]

    for file <-
          ~w(mix.exs AGENTS.md README.md docs/README.md docker-compose.yml web/package.json
             web/src/lib/server/ash/ash_rpc.ts),
        do: assert(File.exists?(Path.join(@root, file)), file)

    refute File.exists?(Path.join(@root, "api"))
    refute File.read!(Path.join(@root, "AGENTS.md")) =~ "cd api"

    assert File.read!(Path.join(@root, "config/config.exs")) =~
             ~s(output_file: "web/src/lib/server/ash/ash_rpc.ts")

    {log, 0} = System.cmd("git", ["log", "--oneline"], cd: @root)
    assert log =~ "Projeto criado pelo mix hidra.new"
  end

  test "rodar o hidra.check de novo continua passando, com o web/" do
    {out, status} =
      System.cmd("mix", ["hidra.check", "--format", "json"], cd: @root, stderr_to_stdout: true)

    assert status == 0, out
    result = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()
    assert Enum.find(result["steps"], &(&1["name"] == "web"))["status"] == "passed"
  end
end
