defmodule HidraNew.IntegrationTest do
  @moduledoc """
  Roda o `mix hidra.new` de verdade, com o Hidra deste checkout, o Postgres pelo `docker compose`
  numa porta livre e o `hidra.check` no fim. Derruba o container e apaga o volume ao terminar.

      mix test --include docker

  Precisa dos archives `igniter_new` e `phx_new` e do Docker rodando.
  """

  use ExUnit.Case, async: false

  @moduletag :docker
  @moduletag timeout: 2_400_000

  @hidra Path.expand("../../../hidra", __DIR__)
  @root Path.expand("../../tmp/integration_new/meu_app", __DIR__)
  @port "55493"

  setup_all do
    File.rm_rf!(Path.dirname(@root))
    File.mkdir_p!(Path.dirname(@root))

    on_exit(fn ->
      System.cmd("docker", ["compose", "down", "-v"], cd: @root, stderr_to_stdout: true)
    end)

    {out, status} =
      System.cmd("mix", ["hidra.new", @root, "--hidra-path", @hidra, "--db-port", @port],
        cd: Path.expand("../..", __DIR__),
        stderr_to_stdout: true
      )

    %{out: out, status: status}
  end

  test "cria o monorepo e termina passando no hidra.check", %{out: out, status: status} do
    assert status == 0, out
    result = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()

    assert result["ok"]
    assert "hidra.check" in result["steps"]

    for file <-
          ~w(AGENTS.md docs/checkpoints/project-state.md docker-compose.yml api/mix.exs api/priv/openapi.json),
        do: assert(File.exists?(Path.join(@root, file)), file)

    assert File.read!(Path.join(@root, "api/lib/meu_app.ex")) =~ "use Boundary"
    {log, 0} = System.cmd("git", ["log", "--oneline"], cd: @root)
    assert log =~ "Projeto criado pelo mix hidra.new"
  end

  test "o setup cria a conta de dono de dev, e ela entra com a senha do seeds.exs" do
    seeds = File.read!(Path.join(@root, "api/priv/repo/seeds.exs"))

    [email, password] =
      Regex.run(~r/dev_owner\("([^"]+)", "([^"]+)"\)/, seeds, capture: :all_but_first)

    script = """
    strategy = AshAuthentication.Info.strategy!(MeuApp.Accounts.User, :password)
    {:ok, user} = AshAuthentication.Strategy.action(strategy, :sign_in, %{"email" => "#{email}", "password" => "#{password}"})
    user = Ash.load!(user, :role, actor: Hidra.Access.system_actor())
    IO.puts("dono:" <> to_string(user.realm) <> ":" <> to_string(user.role.key))
    """

    {out, status} =
      System.cmd(
        "mix",
        ["run", "-e", script],
        cd: Path.join(@root, "api"),
        stderr_to_stdout: true
      )

    assert status == 0, out
    assert out =~ "dono:backoffice:owner"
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
