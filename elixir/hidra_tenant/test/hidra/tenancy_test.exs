defmodule Hidra.TenancyTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Hidra.Fixtures.Tenancy
  alias Hidra.Fixtures.Tenancy.{Note, Plan, Tenant}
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
      assert [error] = Module.verify_domain(Tenancy.Bad.spark_dsl_config())

      assert error.message =~
               "[tenant/declared] Hidra.Fixtures.Tenancy.Bad.Loose não diz se é de tenant ou global"

      assert error.message =~ "--tenant"
      assert error.message =~ "Ver: mix hidra.explain tenant/declared"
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
