# Roadmap

## Resumo

- **Status:** fase 2 implementada em 2026-11-26.
- **Fase atual:** 5 (front) e 5b (módulos de integração: formato, ratelimit e storage) concluídas em 2026-12-06.
- **Ordem de execução:** 1, 2, **3 (usuários e permissões)**, 4, **4b (modularização)**, 5, 2b, 5b, 6. Criação de
  usuários vem primeiro; tenancy e módulos de integração vêm depois.
- **Próximo passo:** validar a skill `hidra` num projeto novo de ponta a ponta; pendência da
  conta com unidade no checkpoint.
- **Gate:** cada fase só começa com a anterior validada pelos testes de integração do pacote
  (projetos gerados no próprio teste).
- **Proibido sem aprovação:** publicar pacotes.

Detalhes abaixo, só para quem vai executar o roadmap.

---

## Fase 1 — `hidra.check` e os primeiros checks

Entrega: pacote `hidra` com `mix hidra.check` (texto e `--format json`, `--changed`),
`mix hidra.explain`, o primeiro `usage-rules.md` e três Credo checks (`ash/no-ash-in-web`,
`ash/no-authorize-false-in-web`, `docs/no-silent-disable`), no formato de mensagem de 4 partes.

Validação: teste de integração que gera um projeto, planta uma violação de cada regra e roda o
`hidra.check` e o hook. Valor sozinha: sim, qualquer projeto Phoenix/Ash ganha checagem imediata.

Resultado (2026-11-25): entregue em `elixir/hidra`, com o hook `mix hidra.hook claude`. Foram
38 testes de unidade e 5 de integração; os de integração geram um projeto, rodam `hidra.check` e
o hook de verdade e confirmam que tudo funciona com stdin fechado. O pacote passa no próprio
`hidra.check`.

## Fase 2 — Boundary e verifiers de API

Entrega: Boundary configurado (web → domains) e os verifiers `api/*` de [03](../spec/03-api.md),
incluindo `api/no-aggregates-in-bulk-routes`.

Validação: um projeto gerado no teste de integração compila limpo com os verifiers ligados; um
caso proibido de cada regra tem teste.
Inclui o campo da página do Ash citada em `Hidra.Rule`, com teste de que nenhuma regra fica sem ele
([ADR 0011](../decisions/0011-documentacao-do-ash-como-fonte.md)).

Resultado (2026-11-26): extensão `Hidra.Domain` com seis verifiers (`api/routes-in-domain`,
`api/index-paginated`, `api/no-aggregates-in-bulk-routes`, `api/authorizer-required`,
`api/primary-read-plain`, `api/explicit-public-fields`), desenho do Boundary com a regra
`boundary/forbidden-reference` e a exigência `check/boundary-config`, e o campo `refs` em
`Hidra.Rule` ([ADR 0013](../decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md)).
`api/contract-versioned` e `api/provider-errors-as-validation` ficam para a fase 4, junto com
`hidra.openapi` e os geradores de integração. Validação: `test/integration/hidra_check_ash_test.exs`
gera um projeto com Ash, AshJsonApi e Boundary, passa limpo e transforma uma rota sem paginação e
um `%Resource{}` na web em achados com arquivo e linha.

## Fase 2b — Tenancy (etapa 5 da modularização, antes da fase 5)

Concluída em 2026-11-30 como o módulo `tenant` ([ADR 0022](../decisions/0022-tenant-declarado-em-ash-explicito.md)):
a multitenancy do Ash escrita no resource (no lugar do `Hidra.Resource, tenant: ...` previsto), o
tenant da conta no scope pelos plugs do rbac, o teste de isolamento gerado e as regras `tenant/*`
de [07](../spec/07-multitenancy.md).

Validação: um projeto multitenant gerado no teste passa limpo, cada regra `tenant/*` tem caso
proibido, e o teste de isolamento gerado passa. Inclui a ordem dos plugs (tenant antes do AshAuthentication) e a
regra `tenant/global-needs-policy`.

## Fase 3 — Usuários e permissões (próxima)

Entrega: a criação de usuários do framework. `mix hidra.install --realms backoffice,product` gera as
contas sobre o AshAuthentication (um `User` e um perfil por realm, [ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md), `Role`, catálogo de
permissões, seed dos papéis built-in), mais `Hidra.Dsl.Permissions`, `Hidra.Dsl.Account` e o
runtime `Hidra.Access` ([02](../spec/02-rbac.md)). Antes, decidir por
ADR se o avaliador usa o `ash_grant` por baixo ([10](../spec/10-modulos.md#permissões-por-que-uma-extensão-própria)).

Etapas: (1) `Hidra.Dsl.Permissions`, `Hidra.Access.can?/2` e `Checks.Can`; (2) `Hidra.Manifest` e
`mix hidra.info` sobre o `Ash.Info.Manifest`; (3) `Hidra.Dsl.Account` (papel, realm, perfis por realm, `assign_role`
com `NoEscalation`), `MeuApp.Scope` sobre o `Ash.Scope` ([ADR 0014](../decisions/0014-ash-scope-no-lugar-de-helper-proprio.md)),
o bypass da permissão reservada, a `rbac/no-role-check` com a lista de atributos de papel, a regra
`api/no-authorize-false-default`, a `api/primary-read-plain` contando as preparations globais e o
`get_by` no "Como corrigir" do `ash/no-ash-in-web`; changes e validations do Hidra como módulos
com `atomic/3`; ator de sistema e bypass reservado ([ADR 0016](../decisions/0016-authorize-always-e-ator-de-sistema.md),
revisto: sem `authorize :always`); conta suspensa sem acesso; `error_message` nas policies geradas pelo
bloco `permissions` (etapa 1 revisada); (4) `Hidra.Resource` pelo `mix ash.gen.base_resource`; (5) `mix hidra.install
--realms` sobre o instalador do AshAuthentication.

Validação: um projeto gerado no teste declara permissões pelo bloco `permissions`, e os testes de
acesso (cobertura, escalada, revogação) passam.

Andamento (2026-11-27): etapa 1 concluída, com testes de comportamento (escrita negada, leitura
vazia, ação pública sem ator) e dos cinco verifiers `rbac/*`, e revisada com o `error_message` nas
policies geradas. Etapa 2 concluída: `Hidra.Manifest` (custom.hidra em resources e actions,
`unused_permissions`) e `mix hidra.info` em texto e JSON. Etapa 3 concluída: `Hidra.Dsl.Account`
(realm, status, papel, perfis, cálculo `profile`, `assign_role`, papel padrão), `NoEscalation`,
ator de sistema, bypass reservado, conta suspensa sem acesso e os ajustes de regra registrados. O
`authorize :always` foi revisto (ADR 0016) e o `MeuApp.Scope` passou para a etapa 5. Etapa 4
concluída: `Hidra.Resource` no pacote (registrado em `base_resources` pelo instalador) e a regra
`ash/resource-authorized`; a auditoria com AshPaperTrail passou para a etapa 5. Etapa 5 concluída: `mix hidra.install`
(Access, Scope, contas pelo AshAuthentication com senha e Google, perfis por realm, plug e
`on_mount`), idempotente e validado num projeto gerado de verdade (seed, cadastro, login e
permissões), com os testes de acesso gerados no projeto passando e `RoleNotInUse` na exclusão de papéis. Ficaram para a fase 4: auditoria com AshPaperTrail (junto com a aba de histórico do
admin), a tela de papéis, o Boundary e a categoria "o próprio ator" (trocar a senha, editar o
perfil).

## Fase 4 — Instalador e geradores

Entrega: `hidra.install`, `hidra.gen.domain`, `hidra.gen.resource`, `hidra.gen.permission`,
`hidra.openapi`, o template do admin LiveView com `hidra.gen.admin` ([08](../spec/08-admin.md)) e o
archive `hidra_new` com as flags de [01](../spec/01-cli-e-templates.md). Todos os geradores seguem o
contrato de [09](../spec/09-geradores.md), com `hidra.gen --list` e `hidra.plan`.

Validação: `mix hidra.new` gera os dois modos de `--admin` com um e com dois realms, e cada projeto passa no `hidra.check`.

Partes: (1) categoria `own` no bloco `permissions`; (2) geradores base, `hidra.gen --list` e
`hidra.plan`; (3) `hidra.openapi`; (4) admin LiveView, tela de papéis e auditoria com AshPaperTrail;
(5) `hidra.new` e Boundary. Andamento (2026-11-27): partes 1, 2 e 3 concluídas; parte 4 concluída (shell do admin, `hidra.gen.admin`, telas de papéis e de contas e auditoria com
`hidra.gen.audit`, [08](../spec/08-admin.md#estado-2026-11-27)); parte 5 concluída em 2026-11-28 (Boundary pelo
`hidra.install` e `hidra.new` só com `api/`, [ADR 0020](../decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md)); o que a parte 2 deixou de fora está em
[09](../spec/09-geradores.md#estado-2026-12-01).

## Fase 4b — Modularização

O Hidra vira um núcleo de lint com módulos opcionais (`hidra_accounts`, `hidra_rbac`,
`hidra_admin`, `hidra_tenant`, `hidra_api`, `hidra_audit`), escolhidos com `mix hidra.new --with`.
Etapas e viabilidade do caminho Ash puro no [plano](modularizacao.md); decisão na
[ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md). A fase 2b
(tenancy) entra depois já como módulo, e o front da fase 5 também.

## Fase 5 — Front

Entrega: template SvelteKit em TypeScript estrito, o template do admin no modo `api`
(`hidra.gen.admin` gerando páginas Svelte), pacote `ts/sveltekit` (`can()`, sessão, cliente por
requisição), `ts/sv` (add-ons `@hidra/sv`, `hidra.gen.page`) e `ts/eslint-plugin`, todos em TypeScript.
Antes, decidir por ADR entre hey-api e `ash_typescript` ([10](../spec/10-modulos.md#cliente-typescript-hey-api-ou-ashtypescript)).

Validação: um projeto gerado faz login, mostra a área segura e lista um recurso pelo SDK
validado com Zod. As regras do front ligadas passam no front gerado.

## Avaliação por agente (a partir da fase 4)

Com `hidra.new` funcionando, o conjunto de tarefas de [06](../spec/06-uso-por-ia.md#como-medir)
passa a rodar a cada release. O resultado fica registrado no checkpoint.

## Fase 5b — Módulos de integração

Entrega: o formato genérico de módulo de integração, em que qualquer lógica entra como resource de
generic actions com o bloco `permissions`, Reactor para passos com desfazer e AshOban para
trabalho durável, mais o gerador `hidra.gen.integration` ([10](../spec/10-modulos.md#módulos-de-integração-formato),
[ADR 0012](../decisions/0012-modulos-como-extensoes-ash.md)). O
primeiro exemplo é `--with storage` e `hidra.gen.attachment` sobre o `ash_storage`; os demais
módulos de [10](../spec/10-modulos.md) entram por demanda.

Validação: um projeto gerado anexa, baixa e remove um arquivo com o serviço `Test`, e com `Disk` em dev.

Estado (2026-12-06): parte 1 feita, o formato e o `hidra.gen.integration` (`--permission`,
`--public`, `--reactor`); parte 2, o módulo `ratelimit` (`ash_rate_limiter`, login protegido,
`--rate-limit`, 429 até o front); parte 3, o módulo `storage` (`ash_storage` do GitHub fixado num
commit, `hidra.gen.attachment`). Validação do roadmap cumprida: anexa, baixa e remove com o
serviço Test (integração do rbac) e com Disk no dev (cenário com Docker). Fase 5b concluída.

## Fase 6 — Skill do Hidra

Mudou (2026-12-06): as skills de scaffold do usuário não têm relação com o Hidra e não mudam. O
Hidra tem a própria skill, no próprio repositório, [`skills/hidra`](../../skills/hidra/SKILL.md),
com dois usos: executar (do zero até o sistema rodando, com `scripts/preflight.sh` para os
requisitos e as portas livres) e consultar (o contrato dos comandos para um orquestrador, em
`references/comandos.md`). Leva cópias das regras de uso do pacote; o
`test/hidra/skill_test.exs` falha quando elas se separam ou quando um link da skill quebra.
