defmodule Hidra.Modules.Tenant do
  @moduledoc """
  Módulo `tenant` do Hidra: multitenancy por atributo (ADR 0006, ADR 0022). Implementa
  `Hidra.Module`: as regras `tenant/*`, a declaração de cada resource no manifest e o que o
  `hidra.gen.resource --tenant`/`--global` acrescenta.
  """

  @behaviour Hidra.Module

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier
  alias Hidra.Modules.Tenant.Gen
  alias Hidra.Rule
  alias Hidra.Tenancy

  @compile {:no_warn_undefined, [Hidra.Modules.Tenant.Gen]}

  @refs ["ash/documentation/topics/advanced/multitenancy.md"]

  @rules [
    %Rule{
      id: "tenant/declared",
      mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Tenant`)",
      origin: "Resource novo sem tenant num SaaS vaza dados entre clientes sem nenhum erro",
      refs: @refs,
      message: "Resource sem declaração de tenant.",
      why:
        "Num projeto com tenant, resource sem `multitenancy` lê e grava dados de todos os clientes. " <>
          "Declarar obriga a decidir: dado de cliente (tenant) ou dado da plataforma (global, com motivo).",
      fix:
        "Dado de cliente: `mix hidra.gen.resource Dominio.Resource --tenant` (ou o bloco " <>
          "`multitenancy` com `strategy :attribute` e `attribute :tenant_id`, mais `belongs_to :tenant`). " <>
          "Global: extensão `Hidra.Dsl.Tenancy` com `tenancy do global \"ADR-0003: motivo\" end`.",
      bad: """
      use Ash.Resource, domain: MeuApp.Blog, data_layer: AshPostgres.DataLayer
      """,
      good: """
      multitenancy do
        strategy :attribute
        attribute :tenant_id
      end

      relationships do
        belongs_to :tenant, MeuApp.Platform.Tenant, allow_nil?: false
      end
      """
    },
    %Rule{
      id: "tenant/global-needs-reason",
      mechanism: "Verifier (Hidra.Dsl.Tenancy.Verifiers.GlobalNeedsReason)",
      origin: "Resource marcado global por conveniência, sem decisão registrada",
      refs: @refs,
      message: "Resource global sem ADR.",
      why:
        "Global quer dizer que todos os clientes veem os mesmos registros. É decisão de produto: " <>
          "fica registrada num ADR, para quem revisa saber que não foi esquecimento.",
      fix:
        "Escreva o ADR em `docs/decisions/` e cite o número: `tenancy do global \"ADR-0003: motivo\" end`. " <>
          "Se o resource tem `multitenancy`, ele é de tenant: tire o bloco `tenancy`.",
      bad: """
      tenancy do
        global "não precisa"
      end
      """,
      good: """
      tenancy do
        global "ADR-0003: o catálogo de planos é o mesmo para todos os clientes"
      end
      """
    }
  ]

  @impl true
  def name, do: :tenant

  @impl true
  def requires, do: []

  @impl true
  def description, do: "multitenancy por atributo (tenant_id) e regras tenant/*"

  @impl true
  def rules, do: @rules

  @impl true
  def annotate_resource(resource) do
    case Tenancy.kind(resource) do
      nil -> %{tenancy: nil}
      :tenant_resource -> %{tenancy: "tenant_resource"}
      kind -> %{tenancy: to_string(kind)}
    end
  end

  @impl true
  def verify_domain(dsl) do
    dsl
    |> Verifier.resources()
    |> Enum.reject(&(Info.embedded?(&1) or Tenancy.kind(&1)))
    |> Enum.map(fn resource ->
      Verifier.error(
        "tenant/declared",
        dsl,
        "#{inspect(resource)} não diz se é de tenant ou global",
        [:resources]
      )
    end)
  end

  @impl true
  def gen_context(igniter, ctx), do: Gen.context(igniter, ctx)
end
