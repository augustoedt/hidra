defmodule Mix.Tasks.Hidra.TenantInstallTest do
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
    |> Igniter.compose_task("hidra.install", ["--with", "tenant", "--yes"])
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  defp compact(igniter, path), do: igniter |> content(path) |> String.replace(~r/[\s()]/, "")

  defp gen(argv),
    do: install() |> apply_igniter!() |> Igniter.compose_task("hidra.gen.resource", argv)

  test "hidra.install --with tenant cria o Tenant e liga o módulo" do
    igniter = install()
    assert igniter.issues == []

    config = content(igniter, "config/config.exs")
    assert config =~ "tenant_resource: Test.Platform.Tenant"
    assert config =~ ~r/modules: \[[^\]]*:tenant/

    tenant = compact(igniter, "lib/test/platform/tenant.ex")
    assert tenant =~ "identity:unique_slug,[:slug],pre_check?:true"
    assert tenant =~ "constraintsone_of:[:active,:suspended]"
    assert tenant =~ "defimplAsh.ToTenantdo"
    refute tenant =~ "multitenancy"
  end

  test "rodar o instalador de novo não muda nada" do
    igniter =
      install()
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.install", ["--with", "tenant", "--yes"])

    assert_unchanged(igniter)
  end

  test "--tenant põe a multitenancy do Ash, o belongs_to e o teste de isolamento" do
    igniter = gen(["Blog.Post", "--attrs", "title:string", "--tenant"])
    assert igniter.issues == []

    post = compact(igniter, "lib/test/blog/post.ex")
    assert post =~ "multitenancydostrategy:attributeattribute:tenant_idend"
    assert post =~ "belongs_to:tenant,Test.Platform.Tenant,allow_nil?:false"

    test = content(igniter, "test/test/blog/post_test.exs")
    assert test =~ "Ash.Seed.seed!(Test.Platform.Tenant"
    assert test =~ "defp opts(actor), do: [actor: actor, tenant: Process.get(:tenant)]"
    assert test =~ ~s(describe "isolamento entre tenants")
  end

  test "--global com ADR põe o bloco tenancy" do
    igniter = gen(["Catalog.Plan", "--global", "ADR-0002: planos iguais para todos"])
    assert igniter.issues == []
    plan = compact(igniter, "lib/test/catalog/plan.ex")
    assert plan =~ "Hidra.Dsl.Tenancy"
    assert plan =~ ~s(tenancydoglobal"ADR-0002:planosiguaisparatodos"end)
    refute plan =~ "multitenancy"
  end

  test "--units cria a unidade como resource de tenant" do
    igniter =
      test_project(files: %{"mix.exs" => @mix_exs})
      |> Igniter.compose_task("hidra.install", ["--with", "tenant", "--yes"])
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.tenant.install", ["--units", "--yes"])

    assert igniter.issues == []
    assert content(igniter, "config/config.exs") =~ "unit_resource: Test.Platform.Unit"
    assert compact(igniter, "lib/test/platform/unit.ex") =~ "multitenancydostrategy:attribute"
  end

  test "--tenant --unit: belongs_to, unit_id no create, policies e testes de unidade" do
    igniter =
      install()
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.tenant.install", ["--units", "--yes"])
      |> apply_igniter!()
      |> Igniter.compose_task(
        "hidra.gen.resource",
        ~w(Sales.Goal --attrs title:string --tenant --unit)
      )

    assert igniter.issues == []
    goal = compact(igniter, "lib/test/sales/goal.ex")
    assert goal =~ "belongs_to:unit,Test.Platform.Unit,allow_nil?:false,public?:true"
    assert goal =~ "create:[:unit_id,:title]"
    assert goal =~ "authorize_ifHidra.Tenancy.Checks.ActorUnit"
    assert goal =~ "authorize_ifexprunit_id==^actor:unit_id"
    assert goal =~ "authorize_ifactor_present"

    test = content(igniter, "test/test/sales/goal_test.exs")
    assert test =~ ~s(describe "unidades")
    assert test =~ "Process.put(:unit, unit.id)"
    assert test =~ "Map.merge(%{unit_id: Process.get(:unit)})"
  end

  test "--unit sem a unidade instalada pede o --units" do
    assert [issue] = gen(~w(Sales.Goal --tenant --unit)).issues
    assert issue =~ "mix hidra.tenant.install --units"
  end

  test "sem --tenant nem --global, recusa com a regra" do
    assert [issue] = gen(["Blog.Post"]).issues
    assert issue =~ "--tenant (dado de cliente)"
    assert issue =~ "tenant/declared"
  end

  test "--global sem ADR é recusado" do
    assert [issue] = gen(["Catalog.Plan", "--global", "porque sim"]).issues
    assert issue =~ "tenant/global-needs-reason"
  end
end
