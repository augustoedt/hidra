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

Há um `User` só ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)). Com `--tenancy attribute`, o realm de
plataforma não tem tenant, e os realms de tenant exigem `tenant_id` no `User`. O perfil de cada
realm guarda os campos próprios daquele tipo de conta.

Na v1, cada conta de tenant pertence a um tenant só. Uma conta em vários tenants, com seletor
de tenant, fica para depois e vai exigir um ADR, porque muda a regra "o tenant vem do ator".

## RBAC com tenancy

- Os papéis built-in são globais (`tenant_id` nulo), compartilhados por todos os tenants e não editáveis.
- Os papéis editáveis pertencem a um tenant: cada cliente cria os próprios papéis sem enxergar os de outro.
- O `Role` usa multitenancy por atributo com `global? true`. A leitura vê os papéis do tenant mais os built-in.
- A atribuição de papel verifica se o papel é built-in ou é do mesmo tenant da conta.
- A permissão e o tenant continuam dimensões separadas: a policy de permissão vem do bloco
  `permissions`, e a de isolamento vem da tenancy ([02](02-rbac.md)).

## Regras (ligadas só com `tenancy: :attribute`)

| ID | Regra | Mecanismo | Motivo |
|---|---|---|---|
| `tenant/declared` | Todo resource declara `tenant: true` ou `tenant: {:global, motivo}` | Verifier | Padrão |
| `tenant/global-needs-reason` | `{:global, motivo}` precisa citar um ADR | Verifier | Padrão |
| `tenant/bypass-needs-policy` | Action com `multitenancy :bypass` tem policy própria e justificativa | Verifier | Busca fora do tenant (por exemplo, achar o tenant pelo email no login) precisa de autorização explícita |
| `tenant/identity-scoped` | Identity com `all_tenants?: true` precisa citar um ADR | Verifier | Unicidade global (como email de login) é decisão de produto, não padrão |
| `tenant/oban-lists-tenants` | Trigger e scheduled action do AshOban em resource de tenant declaram `list_tenants` | Verifier | Job agendado sem tenant roda vazio ou falha |
| `tenant/no-tenant-from-params` | A web passa o tenant só pelo `scope:` (`current_scope`), nunca por `tenant:` montado de `params` ou header | Credo | Tenant vindo do cliente (header ou parâmetro) permite acessar outro tenant |
| `tenant/global-needs-policy` | Resource com `multitenancy global? true` tem policy que restringe a leitura sem tenant | Verifier | Com `global? true` a consulta sem tenant é permitida, e o guia de multitenancy avisa que a autorização precisa cobrir esse caso (o `Role` usa `global? true`) |
| `tenant/generic-action-policy` | Generic action em resource de tenant tem policy própria | Verifier | O catch-all por filter check quebra em generic action |
| `tenant/manual-needs-adr` | Action com `manual` ou `modify_query` em resource de tenant cita um ADR | Verifier | O guia Manual Actions chama as duas de saída de emergência: a implementação manual pode ignorar o filtro de tenant. Opcional, decidido ao implementar a fase 2b |
| `tenant/isolation-tested` | Todo resource de tenant tem o teste de isolamento gerado | Check (`hidra.check`) | Sem teste gerado, o isolamento entre tenants nunca é testado |

## Uso por IA

- `mix hidra.info --format json` informa o modo de tenancy e, para cada resource, se ele é de tenant ou global.
- `mix hidra.gen.resource` pergunta pela flag, não por prompt: `--tenant` ou `--global "ADR-0003"`.
  Sem nenhuma das duas, com tenancy ligada, o gerador falha com a mensagem do `tenant/declared`.
- Com `tenancy: :none`, as regras `tenant/*` não rodam e a flag `--tenant` dá erro explicando que o projeto não tem tenancy.
