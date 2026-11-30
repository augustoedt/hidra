defmodule Mix.Tasks.Hidra.TenantAccountsTest do
  @moduledoc "O tenant junto com contas e RBAC (etapa 5, parte 2)."
  use ExUnit.Case, async: false

  import Igniter.Test

  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    def project, do: [app: :test, version: "0.1.0", elixir: "~> 1.18", deps: deps()]

    defp deps do
      [
        {:ash, "~> 3.0"},
        {:ash_authentication, "~> 4.15"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  defp install(extra \\ []) do
    test_project(files: %{"mix.exs" => @mix_exs})
    |> Igniter.compose_task("hidra.install", ["--with", "accounts,rbac,tenant", "--yes"] ++ extra)
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  defp compact(igniter, path), do: igniter |> content(path) |> String.replace(~r/[\s()]/, "")

  test "a conta ganha tenant (global), email único entre tenants e tenant obrigatório no product" do
    igniter = install()
    assert igniter.issues == []

    user = compact(igniter, "lib/test/accounts/user.ex")
    assert user =~ "multitenancydostrategy:attributeattribute:tenant_idglobal?trueend"
    assert user =~ "belongs_to:tenant,Test.Platform.Tenant,public?:true"
    assert user =~ "identity:unique_email,[:email],all_tenants?:true"
    assert user =~ "authorize_ifHidra.Tenancy.Checks.ActorTenant"

    assert user =~ "validate{Hidra.Tenancy.Validations.TenantRequired,realms:[:product]}"

    assert compact(igniter, "lib/test/accounts/product_profile.ex") =~ "global?true"
    assert compact(igniter, "lib/test/accounts/token.ex") =~ "tenancydoglobal"
    assert content(igniter, "config/config.exs") =~ "tenant_realms: [:product]"
  end

  test "os papéis ganham tenant, e o tenant novo cria os papéis do sistema dele" do
    igniter = install()
    assert compact(igniter, "lib/test/access/role.ex") =~ "global?true"

    assert compact(igniter, "lib/test/platform/tenant.ex") =~
             "Test.Access.Seeds.run_tenanttenant.id"

    assert content(igniter, "lib/test/access/seeds.ex") =~ "def run_tenant(tenant)"
  end

  test "--units põe a unidade opcional na conta" do
    igniter =
      install()
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.tenant.install", ["--units", "--yes"])

    assert compact(igniter, "lib/test/accounts/user.ex") =~
             "belongs_to:unit,Test.Platform.Unit,public?:true"
  end

  test "rodar de novo não muda nada" do
    igniter =
      install()
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.install", ["--with", "accounts,rbac,tenant", "--yes"])

    assert_unchanged(igniter)
  end
end
