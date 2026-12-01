# ADR 0006 — Multitenancy opcional, por atributo

- **Data:** 2026-11-25
- **Status:** aceita (implementada na etapa 5 da modularização)

> **Vigente hoje:** tudo, com três ajustes do [ADR 0022](0022-tenant-declarado-em-ash-explicito.md).
> A escolha é o módulo `tenant` (`--with tenant`), não a flag `--tenancy`. O resource de tenant usa
> a multitenancy do próprio Ash, e o global declara o motivo em `tenancy do global "ADR-..." end`.
> Os papéis do sistema dos realms de tenant são criados em cada tenant, não globais.

## Contexto

Parte dos sistemas atende uma organização só; outros são SaaS com vários clientes.
O framework precisa servir os dois sem obrigar o primeiro a carregar a complexidade do segundo.
Em SaaS multitenant aparecem estes erros quando o tenant depende de cada chamada lembrar dele:

- job agendado sem tenant;
- header de tenant que precisava ser conferido contra o ator;
- generic action quebrando com a policy de isolamento;
- teste de isolamento que nunca foi escrito.

## Decisão

- A tenancy é uma escolha do projeto: `--tenancy none` (padrão) ou `--tenancy attribute`.
- A estratégia é sempre `:attribute` (`tenant_id`). A `:context` (schema por tenant) fica fora da v1.
- O tenant da requisição vem do ator, definido na fronteira (plug e on_mount), nunca de um parâmetro.
- Todo resource declara se é de tenant ou global. Global exige um motivo citando um ADR.
- Cada conta de tenant pertence a um tenant só na v1.

## Consequências

- Os verifiers `tenant/*` só rodam com tenancy ligada; num projeto sem tenancy eles não existem.
- A troca de `none` para `attribute` é suportada pelo `hidra.install`, mas a migração de dados
  precisa de um tenant padrão.
- Os papéis editáveis passam a ser por tenant, e os built-in continuam globais ([07](../spec/07-multitenancy.md#rbac-com-tenancy)).

## Como verificar

- Num projeto com `--tenancy attribute`, `mix hidra.info --format json` lista todo resource como `tenant` ou `global`, e nenhum sem classificação.
- O teste de isolamento gerado passa para cada resource de tenant.
