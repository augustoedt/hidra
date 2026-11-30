defmodule Hidra.TenancyTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Hidra.Fixtures.Tenancy
  alias Hidra.Fixtures.Tenancy.{Member, Note, Plan, Report, Tenant, Unit}
  alias Hidra.Modules.Tenant, as: Module

  describe "declaração" do
    test "tenant, global e o próprio tenant" do
      assert Hidra.Tenancy.kind(Note) == :tenant
      assert Hidra.Tenancy.kind(Plan) == :global
      assert Hidra.Tenancy.kind(Tenant) == :tenant_resource
      assert Hidra.Tenancy.kind(Tenancy.Bad.Loose) == nil
    end

    test "o manifest anota cada resource" do
      assert Module.annotate_resource(Note) == %{tenancy: "tenant"}
      assert Module.annotate_resource(Plan) == %{tenancy: "global"}
    end
  end

  describe "tenant/declared" do
    test "domain com tudo declarado passa" do
      assert Module.verify_domain(Tenancy.spark_dsl_config()) == []
    end

    test "acusa resource sem declaração, com a correção" do
      errors = Module.verify_domain(Tenancy.Bad.spark_dsl_config())
      assert error = Enum.find(errors, &(&1.message =~ "Bad.Loose"))

      assert error.message =~
               "[tenant/declared] Hidra.Fixtures.Tenancy.Bad.Loose não diz se é de tenant ou global"

      assert error.message =~ "--tenant"
      assert error.message =~ "Ver: mix hidra.explain tenant/declared"
    end
  end

  describe "tenant/global-needs-policy" do
    test "acusa global? true sem a policy de tenant do ator" do
      messages = Enum.map(Module.verify_domain(Tenancy.Bad.spark_dsl_config()), & &1.message)

      assert Enum.any?(
               messages,
               &(&1 =~
                   "[tenant/global-needs-policy] Hidra.Fixtures.Tenancy.Bad.Open tem `global? true`")
             )
    end

    test "conta de tenant só alcança o próprio; conta sem tenant, todos" do
      a = Ash.Seed.seed!(Tenant, %{name: "A", slug: "ma"})
      b = Ash.Seed.seed!(Tenant, %{name: "B", slug: "mb"})
      platform = %{id: Ash.UUID.generate()}
      in_a = %{id: Ash.UUID.generate(), tenant_id: a.id}

      create = fn actor, tenant ->
        Member
        |> Ash.Changeset.for_create(:create, %{email: "x"}, actor: actor, tenant: tenant)
        |> Ash.create()
      end

      assert {:ok, _} = create.(in_a, a.id)
      assert {:error, %Ash.Error.Forbidden{}} = create.(in_a, b.id)
      assert {:ok, _} = create.(platform, b.id)

      assert [%{tenant_id: tenant}] = Ash.read!(Member, actor: in_a)
      assert tenant == a.id
      assert length(Ash.read!(Member, actor: platform)) == 2
    end
  end

  describe "regras do resource de tenant" do
    setup do
      %{messages: Enum.map(Module.verify_domain(Tenancy.Bad.spark_dsl_config()), & &1.message)}
    end

    test "tenant/identity-scoped: identity entre todos os tenants sem ADR", %{messages: messages} do
      assert Enum.any?(
               messages,
               &(&1 =~
                   "[tenant/identity-scoped] Hidra.Fixtures.Tenancy.Bad.Shared, identity :unique_code")
             )
    end

    test "tenant/bypass-needs-policy: action que ignora o tenant sem policy própria", %{
      messages: messages
    } do
      assert Enum.any?(
               messages,
               &(&1 =~ "[tenant/bypass-needs-policy] Hidra.Fixtures.Tenancy.Bad.Shared.everywhere")
             )
    end

    test "tenant/generic-action-policy: generic action sem policy", %{messages: messages} do
      assert Enum.any?(
               messages,
               &(&1 =~
                   "[tenant/generic-action-policy] Hidra.Fixtures.Tenancy.Bad.Shared.recalculate")
             )
    end

    test "o domain correto não tem esses achados" do
      assert Module.verify_domain(Tenancy.spark_dsl_config()) == []
    end
  end

  describe "tenant/global-needs-reason" do
    test "global sem ADR é acusado na compilação" do
      output =
        capture_io(:stderr, fn ->
          Code.compile_string("""
          defmodule Hidra.Fixtures.Tenancy.NoReason do
            use Ash.Resource,
              domain: nil,
              validate_domain_inclusion?: false,
              data_layer: Ash.DataLayer.Ets,
              extensions: [Hidra.Dsl.Tenancy]

            tenancy do
              global "não precisa"
            end

            attributes do
              uuid_primary_key :id
            end
          end
          """)
        end)

      assert output =~ "[tenant/global-needs-reason]"
    end

    test "o motivo com ADR passa" do
      assert Hidra.Tenancy.adr?("ADR-0003: planos")
      assert Hidra.Tenancy.adr?("adr 12")
      refute Hidra.Tenancy.adr?("não precisa")
    end
  end

  describe "unidade dentro do tenant (policies geradas pelo --unit)" do
    setup do
      tenant = Ash.Seed.seed!(Tenant, %{name: "T", slug: "t"})
      a = Ash.Seed.seed!(Unit, %{name: "A", tenant_id: tenant.id})
      b = Ash.Seed.seed!(Unit, %{name: "B", tenant_id: tenant.id})
      %{tenant: tenant.id, a: a.id, b: b.id}
    end

    defp create_in(actor, unit, tenant) do
      Report
      |> Ash.Changeset.for_create(:create, %{body: "x", unit_id: unit},
        actor: actor,
        tenant: tenant
      )
      |> Ash.create()
    end

    test "conta com unidade cria só na própria; sem unidade, em qualquer uma", ctx do
      in_a = %{id: Ash.UUID.generate(), unit_id: ctx.a}
      assert {:ok, _} = create_in(in_a, ctx.a, ctx.tenant)
      assert {:error, %Ash.Error.Forbidden{}} = create_in(in_a, ctx.b, ctx.tenant)
      assert {:ok, _} = create_in(%{id: Ash.UUID.generate()}, ctx.b, ctx.tenant)
    end

    test "conta com unidade lê, altera e exclui só a própria", ctx do
      all = %{id: Ash.UUID.generate()}
      in_a = %{id: Ash.UUID.generate(), unit_id: ctx.a}
      {:ok, _} = create_in(all, ctx.a, ctx.tenant)
      {:ok, of_b} = create_in(all, ctx.b, ctx.tenant)

      assert [%{unit_id: unit}] = Ash.read!(Report, actor: in_a, tenant: ctx.tenant)
      assert unit == ctx.a
      assert length(Ash.read!(Report, actor: all, tenant: ctx.tenant)) == 2

      assert {:error, _} =
               of_b
               |> Ash.Changeset.for_update(:update, %{body: "y"}, actor: in_a, tenant: ctx.tenant)
               |> Ash.update()

      assert {:error, _} = Ash.destroy(of_b, actor: in_a, tenant: ctx.tenant)
    end
  end

  describe "isolamento do Ash (o que o teste gerado prova)" do
    setup do
      a = Ash.Seed.seed!(Tenant, %{name: "A", slug: "a"})
      b = Ash.Seed.seed!(Tenant, %{name: "B", slug: "b"})

      note =
        Note
        |> Ash.Changeset.for_create(:create, %{body: "x"}, tenant: a)
        |> Ash.create!()

      %{a: a, b: b, note: note}
    end

    test "o tenant vira o tenant_id e filtra a leitura", %{a: a, b: b, note: note} do
      assert note.tenant_id == a.id
      assert {:ok, [_]} = Ash.read(Note, tenant: a)
      assert {:ok, []} = Ash.read(Note, tenant: b.id)
      assert {:error, _} = Ash.read(Note)
    end

    test "outro tenant não altera nem exclui", %{b: b, note: note} do
      assert {:error, _} =
               note
               |> Ash.Changeset.for_update(:update, %{body: "y"}, tenant: b.id)
               |> Ash.update()

      assert {:error, _} = Ash.destroy(note, tenant: b.id)
    end
  end
end
