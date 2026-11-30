# ADR 0022 — Tenant declarado em Ash explícito, num pacote próprio

- **Data:** 2026-11-30
- **Status:** aceita
- **Depende de:** [ADR 0006](0006-multitenancy-opcional-por-atributo.md) (multitenancy por atributo),
  [ADR 0021](0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md) (módulos opcionais)

## Contexto

A [spec 07](../spec/07-multitenancy.md) previa `use Hidra.Resource, tenant: true`. Com a
modularização, o `Hidra.Resource` ficou no pacote `hidra_rbac`, e o tenant é um módulo que depende
só do núcleo: um projeto pode ter tenant sem RBAC. A declaração precisava de outro lugar.

## Decisão

- O módulo `tenant` é o pacote `elixir/hidra_tenant`, instalado por `mix hidra.install --with tenant`.
- **Resource de tenant usa a multitenancy do próprio Ash**, escrita no resource: bloco
  `multitenancy` com `strategy :attribute` e `attribute :tenant_id`, mais `belongs_to :tenant`.
  Nada de bloco do Hidra gerando isso por baixo: a IA e quem revisa leem Ash comum.
- **Resource global declara o motivo** com a extensão `Hidra.Dsl.Tenancy`:
  `tenancy do global "ADR-0003: motivo" end`. O motivo cita um ADR do projeto.
- O próprio resource de tenant (`config :hidra, tenant_resource:`) não declara nada.
- `mix hidra.gen.resource` exige `--tenant` ou `--global "ADR-..."` quando o módulo está ligado,
  e gera o teste de isolamento para resource de tenant.
- As regras que olham todos os resources de um domain (como `tenant/declared`) rodam pelo
  contrato `Hidra.Module.verify_domain/1`, chamado pelo verifier
  `Hidra.Domain.Verifiers.ModuleRules` do núcleo. O gerador ganhou o gancho
  `Hidra.Module.gen_context/2`, que roda antes do acesso.

- Unidade dentro do tenant, opcional (`--units` no instalador, `--unit` no gerador): a
  separação entre unidades é policy escrita no resource, não multitenancy, porque a conta sem
  unidade precisa ler o tenant todo sem exceção ao filtro de tenant.

- Contas e RBAC (parte 2): `User`, perfis e `Role` com `multitenancy global? true` e as
  policies `Hidra.Tenancy.Checks.ActorTenant` (conta com tenant só alcança o próprio;
  `tenant/global-needs-policy`); email único entre tenants; papéis do sistema dos realms de tenant
  criados em cada tenant, não globais. O rbac e o accounts tratam o tenant sem depender do pacote:
  olham o campo `tenant_id` quando ele existe.

## Consequências

- A spec 07 troca `use Hidra.Resource, tenant: ...` pela forma acima; o resto dela continua.
- Projeto sem o pacote não tem regra `tenant/*`, e `--tenant` dá erro dizendo qual pacote falta.
- Os testes gerados passam o tenant em todas as chamadas (`opts/1`), com ou sem RBAC.

## Como verificar

- `cd elixir/hidra_tenant && mix test --include integration`: o projeto gerado compila, os testes
  de isolamento gerados passam e um resource sem declaração é acusado com `[tenant/declared]`.
