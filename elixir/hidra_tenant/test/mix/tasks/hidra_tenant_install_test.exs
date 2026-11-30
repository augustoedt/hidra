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
