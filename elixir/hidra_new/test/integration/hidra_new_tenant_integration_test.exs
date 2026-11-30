defmodule HidraNew.TenantIntegrationTest do
  @moduledoc """
  Cenário multitenant (`--with accounts,rbac,admin,tenant`, ADR 0022 do Hidra). Roda o
  `mix hidra.new` de verdade com o Postgres pelo `docker compose` numa porta livre, acrescenta as
  unidades e um resource de tenant com unidade, e termina com o `hidra.check` (que roda os testes
  gerados: acesso, isolamento entre tenants e unidades) no Postgres. Derruba o container e apaga o
  volume ao terminar.

      mix test --include docker
  """

  use ExUnit.Case, async: false

  @moduletag :docker
  @moduletag timeout: 2_400_000

  @hidra Path.expand("../../../hidra", __DIR__)
  @root Path.expand("../../tmp/integration_tenant/saas", __DIR__)
  @port "55495"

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
          "accounts,rbac,admin,tenant"
        ],
        cd: Path.expand("../..", __DIR__),
        stderr_to_stdout: true
      )

    %{out: out, status: status}
  end

  test "multitenant: conta, papéis e tenant, termina passando no hidra.check", %{
    out: out,
    status: status
  } do
    assert status == 0, out
    result = out |> String.split("\n", trim: true) |> List.last() |> JSON.decode!()
    assert result["ok"]
    assert result["modules"] == ["accounts", "rbac", "admin", "tenant"]

    api = Path.join(@root, "api")
    assert File.read!(Path.join(api, "mix.exs")) =~ "hidra_tenant"
    assert File.read!(Path.join(api, "lib/saas/accounts/user.ex")) =~ "global? true"
    assert File.read!(Path.join(api, "lib/saas/platform/tenant.ex")) =~ "run_tenant"
    assert File.read!(Path.join(@root, "AGENTS.md")) =~ "Multitenant"
  end

  test "unidade e resource de tenant com unidade: migração, testes gerados e hidra.check no Postgres" do
    api = Path.join(@root, "api")

    for args <- [
          ~w(hidra.tenant.install --units --yes),
          ~w(hidra.gen.resource Sales.Goal --attrs title:string --tenant --unit --label metas --yes),
          ~w(ash.codegen add_units_and_goals)
        ] do
      {out, status} = System.cmd("mix", args, cd: api, stderr_to_stdout: true)
      assert status == 0, "mix #{Enum.join(args, " ")}\n#{out}"
    end

    {out, status} =
      System.cmd("mix", ["hidra.check", "--format", "json"], cd: api, stderr_to_stdout: true)

    assert status == 0, out
    assert File.read!(Path.join(api, "test/saas/sales/goal_test.exs")) =~ ~s(describe "unidades")
  end
end
