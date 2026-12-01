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
  alias Hidra.Tenancy.Verify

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
    },
    %Rule{
      id: "tenant/global-needs-policy",
      mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Tenant`)",
      origin:
        "Com `global? true` a consulta sem tenant é permitida e devolve dados de todos os tenants",
      refs: @refs,
      message: "Resource com `multitenancy global? true` sem a policy de tenant do ator.",
      why:
        "`global? true` deixa a consulta rodar sem tenant (a plataforma e o login precisam disso). " <>
          "Sem uma policy, a conta de um tenant que consulte sem tenant lê os registros de todos. O guia " <>
          "de multitenancy do Ash avisa que a autorização precisa cobrir esse caso.",
      fix:
        "Acrescente as policies: na criação, `authorize_if Hidra.Tenancy.Checks.ActorTenant`; na " <>
          "leitura, alteração e exclusão, `authorize_if expr(is_nil(^actor(:tenant_id)))` e " <>
          "`authorize_if expr(tenant_id == ^actor(:tenant_id))`.",
      bad: """
      multitenancy do
        strategy :attribute
        attribute :tenant_id
        global? true
      end
      """,
      good: """
      policies do
        policy action_type(:create) do
          authorize_if Hidra.Tenancy.Checks.ActorTenant
        end

        policy action_type([:read, :update, :destroy]) do
          authorize_if expr(is_nil(^actor(:tenant_id)))
          authorize_if expr(tenant_id == ^actor(:tenant_id))
        end
      end
      """
    }
  ]

  @rules @rules ++
           [
             %Rule{
               id: "tenant/identity-scoped",
               mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Tenant`)",
               origin: "Unicidade global (como o email de login) decidida sem registro",
               refs: @refs,
               message: "Identity com `all_tenants?: true` sem ADR.",
               why:
                 "Num resource de tenant, a identity vale dentro do tenant; `all_tenants?: true` a torna " <>
                   "única entre todos os clientes. É decisão de produto (por exemplo, uma conta é de um " <>
                   "tenant só) e fica registrada.",
               fix:
                 "Cite o ADR no resource: extensão `Hidra.Dsl.Tenancy` e " <>
                   "`tenancy do all_tenants unique_email: \"ADR-0006: motivo\" end`.",
               bad: """
               identities do
                 identity :unique_email, [:email], all_tenants?: true
               end
               """,
               good: """
               tenancy do
                 all_tenants unique_email: "ADR-0006: uma conta é de um tenant só"
               end
               """
             },
             %Rule{
               id: "tenant/bypass-needs-policy",
               mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Tenant`)",
               origin:
                 "Busca fora do tenant (achar a conta pelo email no login) sem autorização explícita",
               refs: @refs ++ ["ash/documentation/dsls/DSL-Ash.Resource.md"],
               message: "Action que ignora o tenant (`multitenancy :bypass`) sem policy própria.",
               why:
                 "`multitenancy :bypass` (ou `:bypass_all`, `:allow_global`) tira o filtro de tenant da action. " <>
                   "Sem uma policy só dela, quem pode chamar a action alcança dados de todos os tenants.",
               fix:
                 "Escreva uma policy com a condição `action(:nome)` para a action, e cite o ADR na " <>
                   "`description` da action.",
               bad: """
               read :by_email do
                 multitenancy :bypass
               end
               """,
               good: """
               read :by_email do
                 description "ADR-0007: o login acha a conta sem o tenant"
                 multitenancy :bypass
               end

               policies do
                 policy action(:by_email) do
                   authorize_if AshAuthentication.Checks.AshAuthenticationInteraction
                 end
               end
               """
             },
             %Rule{
               id: "tenant/generic-action-policy",
               mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Tenant`)",
               origin: "Generic action em resource de tenant coberta só pelas policies de filtro",
               refs: @refs ++ ["ash/documentation/topics/security/policies.md"],
               message: "Generic action em resource de tenant sem policy própria.",
               why:
                 "As policies de tenant são filtros (leitura, alteração, exclusão) e um check de criação; " <>
                   "generic action não tem registro para filtrar. Sem policy que se aplique a ela, a action é " <>
                   "negada, ou fica aberta se alguém acrescentar um `authorize_if always()` geral.",
               fix:
                 "Escreva uma policy com `action(:nome)` ou `action_type(:action)` que decida quem chama a " <>
                   "action e em qual tenant.",
               bad: """
               action :recalculate, :integer do
                 run fn input, ctx -> {:ok, 0} end
               end
               """,
               good: """
               policies do
                 policy action(:recalculate) do
                   authorize_if actor_attribute_equals(:role_key, "manager")
                 end
               end
               """
             },
             %Rule{
               id: "tenant/oban-lists-tenants",
               mechanism: "Verifier (Hidra.Domain.Verifiers.ModuleRules, `Hidra.Modules.Tenant`)",
               origin: "Job agendado em resource de tenant rodando sem tenant",
               refs: @refs ++ ["ash_oban/documentation/dsls/DSL-AshOban.md"],
               message: "Trigger do AshOban em resource de tenant sem `list_tenants`.",
               why:
                 "O job roda fora de uma requisição, sem conta logada: sem `list_tenants`, ele não sabe em " <>
                   "quais tenants rodar e falha ou não acha nada.",
               fix:
                 "Declare `list_tenants` no bloco `oban` (ou no trigger), por exemplo uma função que lê os " <>
                   "tenants ativos.",
               bad: """
               oban do
                 triggers do
                   trigger :process do
                     action :process
                   end
                 end
               end
               """,
               good: """
               oban do
                 list_tenants MeuApp.Platform.ActiveTenants

                 triggers do
                   trigger :process do
                     action :process
                   end
                 end
               end
               """
             },
             %Rule{
               id: "tenant/no-tenant-from-params",
               mechanism: "Credo (Hidra.Credo.Check.NoTenantFromParams)",
               origin: "Tenant vindo de header ou parâmetro permite acessar outro tenant",
               refs: @refs ++ ["ash/documentation/topics/security/actors-and-authorization.md"],
               message: "A web passa o tenant fora do scope.",
               why:
                 "O tenant da web vem da conta logada, no `current_scope`. Um `tenant:` montado na web (de " <>
                   "parâmetro, header ou subdomínio) deixa o cliente escolher o tenant e ler dados de outro.",
               fix:
                 "Chame a code interface com `scope: socket.assigns.current_scope` (ou `conn.assigns`), sem " <>
                   "`tenant:` nem `set_tenant`.",
               bad: """
               Blog.list_posts!(tenant: params["tenant_id"], actor: user)
               """,
               good: """
               Blog.list_posts!(scope: socket.assigns.current_scope)
               """
             },
             %Rule{
               id: "tenant/isolation-tested",
               mechanism: "Credo (Hidra.Credo.Check.IsolationTested)",
               origin: "Resource de tenant cujo isolamento nunca foi testado",
               refs: @refs,
               message: "Resource de tenant sem o teste de isolamento.",
               why:
                 "O isolamento entre tenants é a garantia que não pode falhar. O teste gerado prova que um " <>
                   "tenant não lê, não altera e não exclui o registro de outro.",
               fix:
                 "Gere o resource com `mix hidra.gen.resource ... --tenant`, ou escreva no arquivo de teste " <>
                   "do mesmo caminho o `describe \"isolamento entre tenants\"` como o gerador faz.",
               bad: """
               # lib/meu_app/blog/post.ex com multitenancy e test/meu_app/blog/post_test.exs sem o teste
               """,
               good: """
               describe "isolamento entre tenants" do
                 test "o registro de um tenant não aparece em outro", %{other: other} do
                   assert {:ok, []} = Ash.read(Post, tenant: other, authorize?: false)
                 end
               end
               """
             }
           ]

  @impl true
  def questions do
    [
      %{
        id: "tenant_scope",
        text:
          "Este dado é de cada cliente (cada um vê só o seu) ou da plataforma (igual para todos)?",
        why:
          "Todo recurso num projeto com tenant declara o lado (tenant/declared). Da plataforma exige um ADR.",
        type: "choice",
        when: nil,
        answers: [
          %{
            value: "cliente",
            label: "De cada cliente",
            effect: %{resource_opts: %{"tenant" => true}}
          },
          %{
            value: "plataforma",
            label: "Da plataforma",
            effect: %{resource_opts: %{"global" => "<ADR-NNNN: motivo>"}}
          }
        ]
      },
      %{
        id: "tenant_unit",
        text: "Dentro de cada cliente, cada unidade (filial, setor) vê só os registros dela?",
        why:
          "Com --unit, a conta presa a uma unidade só alcança a própria; precisa do mix hidra.tenant.install --units.",
        type: "choice",
        when: %{"tenant_scope" => "cliente"},
        answers: [
          %{value: "sim", label: "Sim", effect: %{resource_opts: %{"unit" => true}}},
          %{value: "nao", label: "Não", effect: %{}}
        ]
      }
    ]
  end

  @impl true
  def name, do: :tenant

  @impl true
  def requires, do: []

  @impl true
  def description, do: "multitenancy por atributo (tenant_id) e regras tenant/*"

  @impl true
  def rules, do: @rules

  @impl true
  def credo_checks, do: [Hidra.Credo.Check.NoTenantFromParams, Hidra.Credo.Check.IsolationTested]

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
    resources = dsl |> Verifier.resources() |> Enum.reject(&Info.embedded?/1)
    tenant_resources = Enum.filter(resources, &(Info.multitenancy_strategy(&1) == :attribute))

    undeclared(dsl, resources) ++
      open_global(dsl, resources) ++
      Enum.flat_map(tenant_resources, &Verify.resource(dsl, &1))
  end

  defp undeclared(dsl, resources) do
    resources
    |> Enum.reject(&Tenancy.kind/1)
    |> Enum.map(fn resource ->
      Verifier.error(
        "tenant/declared",
        dsl,
        "#{inspect(resource)} não diz se é de tenant ou global",
        [:resources]
      )
    end)
  end

  defp open_global(dsl, resources) do
    resources
    |> Enum.filter(
      &(Info.multitenancy_global?(&1) == true and not Tenancy.actor_tenant_policy?(&1))
    )
    |> Enum.map(fn resource ->
      Verifier.error(
        "tenant/global-needs-policy",
        dsl,
        "#{inspect(resource)} tem `global? true` e nenhuma policy com Hidra.Tenancy.Checks.ActorTenant",
        [:resources]
      )
    end)
  end

  @impl true
  def gen_context(igniter, ctx), do: Gen.context(igniter, ctx)
end
