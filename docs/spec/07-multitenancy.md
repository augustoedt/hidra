# 07 — Multitenancy

Decidido por [ADR 0006](../decisions/0006-multitenancy-opcional-por-atributo.md).

## Modos

| `--tenancy` | O que gera | Quando usar |
|---|---|---|
| `none` (padrão) | Nada de tenant. As regras de tenant ficam desligadas. | Sistema de uma organização só. |
| `attribute` | Resource `Tenant`, `tenant_id` nos resources de tenant, plug de tenant, policies e testes de isolamento | SaaS com vários clientes no mesmo banco. |

A estratégia `:context` do Ash (um schema Postgres por tenant) fica fora da v1. Ela entra só
se um projeto precisar de isolamento físico, com um ADR próprio.

O modo é gravado na configuração e é ele que liga ou desliga as regras:

```elixir
config :hidra, tenancy: :attribute, tenant_resource: MeuApp.Platform.Tenant
```

Trocar de `none` para `attribute` depois de o projeto existir é suportado:
`mix hidra.install --tenancy attribute` mostra o diff e gera a migração. A migração precisa de
um tenant padrão para os dados que já existem.

## O que o modo `attribute` gera

| Peça | Comportamento |
|---|---|
| `MeuApp.Platform.Tenant` | Resource global com `name`, `slug` e `status` (`:active`, `:suspended`) |
| `hidra.gen.resource --tenant` | Escreve no resource o `multitenancy strategy :attribute, attribute :tenant_id` do Ash e o `belongs_to :tenant` |
| `Hidra.Tenancy.Plug` | Define o tenant da requisição **a partir do ator**, nunca de parâmetro ou header livre, e o coloca no `current_scope` ([ADR 0014](../decisions/0014-ash-scope-no-lugar-de-helper-proprio.md)). Com contas de tenant, roda **antes** dos plugs do AshAuthentication: sem o tenant, o login não acha o usuário nem o token (guia de multitenancy do Ash) |
| `on_mount :load_tenant` | O mesmo para LiveView, recarregado a cada evento junto com o papel |
| Policy de isolamento | Gerada pela extensão: o ator só alcança registros do próprio tenant |
| Teste de isolamento | Por resource: um ator do tenant A não lê, não altera e não exclui dados do tenant B |
| Sessão | `GET /api/session` devolve o tenant ativo (id, nome, status) |

## Resources de tenant e resources globais

Todo resource declara a que lado pertence. Não existe padrão implícito
([ADR 0022](../decisions/0022-tenant-declarado-em-ash-explicito.md)):

```elixir
# dado de tenant: a multitenancy do próprio Ash (mix hidra.gen.resource ... --tenant)
multitenancy do
  strategy :attribute
  attribute :tenant_id
end

relationships do
  belongs_to :tenant, MeuApp.Platform.Tenant, allow_nil?: false
end

# global, com motivo (mix hidra.gen.resource ... --global "ADR-0003: motivo")
use Ash.Resource, extensions: [Hidra.Dsl.Tenancy]

tenancy do
  global "ADR-0003: o catálogo de planos é o mesmo para todos os clientes"
end
```

## Unidade dentro do tenant (opcional)

Um segundo nível, para tenant com partes que não se veem entre si (filiais, setores): a conta
pode ficar presa a uma unidade e só alcança os registros dela; conta sem unidade (a gestão do
tenant) alcança o tenant todo. A separação entre tenants continua sendo a multitenancy do Ash; a
entre unidades é policy, dentro do tenant.

| Peça | Comportamento |
|---|---|
| `mix hidra.tenant.install --units` | Gera `MeuApp.Platform.Unit` (resource de tenant) e grava `config :hidra, unit_resource:` |
| `mix hidra.gen.resource ... --tenant --unit` | `belongs_to :unit`, `unit_id` aceito no create e duas policies: na criação, `Hidra.Tenancy.Checks.ActorUnit` (o Ash não aceita filtro em create); na leitura, alteração e exclusão, `expr(is_nil(^actor(:unit_id)))` ou `expr(unit_id == ^actor(:unit_id))` |
| Teste gerado | A conta da unidade A cria só em A e lê só A; a conta sem unidade lê as duas |

O ator precisa ter `unit_id` (a conta, com o módulo accounts; [parte 2](../plans/modularizacao.md)).
Ator sem o campo conta como "sem unidade".

## Contas e tenancy

Há um `User` só ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)). Com o
módulo tenant e o accounts ([ADR 0022](../decisions/0022-tenant-declarado-em-ash-explicito.md)):

- O `User` e os perfis têm `multitenancy strategy :attribute, global? true`: a conta da plataforma
  (realm `backoffice`) não tem tenant; as dos realms de tenant (`config :hidra, tenant_realms:`,
  padrão `[:product]`) exigem tenant (`Hidra.Tenancy.Validations.TenantRequired`).
- O email é único entre todos os tenants (`identity :unique_email, [:email], all_tenants?: true`):
  uma conta é de um tenant só, e o login acha a conta sem saber o tenant.
- A conta é criada no tenant da chamada (`tenant:`); o perfil e o papel padrão vêm do mesmo tenant.
- O token do AshAuthentication é global (`tenancy do global "ADR-0022 (Hidra): ..." end`).
- O scope da requisição (`Hidra.Access.Plug` e `LiveAuth`) leva o tenant da conta em
  `current_tenant`. O tenant vem do ator, nunca de parâmetro.
- Com unidades, a conta tem `unit_id` opcional.

Na v1, cada conta de tenant pertence a um tenant só. Uma conta em vários tenants, com seletor
de tenant, fica para depois e vai exigir um ADR, porque muda a regra "o tenant vem do ator".

## RBAC com tenancy

- O `Role` tem `multitenancy global? true`: os papéis da plataforma (realm `backoffice`) não têm
  tenant; os dos realms de tenant são de cada tenant, e cada cliente cria os próprios sem enxergar
  os de outro.
- Os papéis do sistema dos realms de tenant são criados em cada tenant novo
  (`Seeds.run_tenant/1`, chamado na criação do tenant); `Seeds.run/0` cria os da plataforma.
  Mudou do desenho anterior (papéis do sistema globais, `tenant_id` nulo): o filtro de tenant do Ash
  compara igualdade e não traria os papéis sem tenant numa leitura com tenant.
- O papel padrão e a atribuição de papel exigem papel do mesmo tenant da conta
  (`Hidra.Access.Tenant`); o admin só oferece os papéis do tenant da conta.
- A permissão e o tenant continuam dimensões separadas: a policy de permissão vem do bloco
  `permissions`, e a de tenant, das policies `Hidra.Tenancy.Checks.ActorTenant`
  ([02](02-rbac.md)).

## Regras (ligadas com o módulo tenant)

Todas implementadas no pacote `hidra_tenant`, com caso proibido testado, salvo onde indicado. As
de domain rodam no verifier `Hidra.Domain.Verifiers.ModuleRules` do núcleo
(`Hidra.Module.verify_domain/1`); as de Credo entram pelo plugin `Hidra.Credo`
(`Hidra.Module.credo_checks/0`). `mix hidra.explain <regra>` traz o texto completo.

| ID | Regra | Mecanismo |
|---|---|---|
| `tenant/declared` | Todo resource é de tenant (multitenancy do Ash) ou global (`tenancy do global "ADR-..." end`) | Verifier de domain |
| `tenant/global-needs-reason` | `global` cita um ADR e não convive com `multitenancy` | Verifier da extensão `Hidra.Dsl.Tenancy` |
| `tenant/global-needs-policy` | `multitenancy global? true` tem a policy `Hidra.Tenancy.Checks.ActorTenant` | Verifier de domain |
| `tenant/identity-scoped` | Identity com `all_tenants?: true` cita um ADR (`tenancy do all_tenants nome: "ADR-..." end`) | Verifier de domain |
| `tenant/bypass-needs-policy` | Action com `multitenancy :bypass` (ou `:bypass_all`, `:allow_global`) tem policy `action(:nome)` e ADR na `description` | Verifier de domain |
| `tenant/generic-action-policy` | Generic action em resource de tenant tem policy `action(:nome)` ou `action_type(:action)` | Verifier de domain |
| `tenant/oban-lists-tenants` | Trigger do AshOban em resource de tenant tem `list_tenants` (no bloco ou no trigger) | Verifier de domain (sem caso testado: o pacote não depende do AshOban) |
| `tenant/no-tenant-from-params` | A web não passa `tenant:` nem chama `set_tenant`; o tenant vem do `scope:` | Credo |
| `tenant/isolation-tested` | Resource de tenant (sem `global? true`) tem o `describe "isolamento entre tenants"` no teste do mesmo caminho | Credo |
| `tenant/manual-needs-adr` | Action `manual` ou com `modify_query` em resource de tenant cita um ADR | Não implementada (opcional; entra se o uso pedir) |

## Uso por IA

- `mix hidra.info --format json` informa o modo de tenancy e, para cada resource, se ele é de tenant ou global.
- `mix hidra.gen.resource` pergunta pela flag, não por prompt: `--tenant` ou `--global "ADR-0003"`.
  Sem nenhuma das duas, com tenancy ligada, o gerador falha com a mensagem do `tenant/declared`.
- Com `tenancy: :none`, as regras `tenant/*` não rodam e a flag `--tenant` dá erro explicando que o projeto não tem tenancy.
