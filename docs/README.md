# Documentação do Hidra

## Como navegar

`README.md` → [checkpoint](checkpoints/project-state.md) → [especificação](spec/00-visao-geral.md)
→ ADRs e roadmap.

## Antes de… → leia

| Antes de… | Leia |
|---|---|
| Atualizar o Hidra num projeto já gerado (versão nova) | [Changelog](CHANGELOG.md), seção "Projetos já gerados" da versão |
| Começar a implementar qualquer parte | [Roadmap](plans/roadmap.md), [checkpoint](checkpoints/project-state.md) e as páginas do Ash da área no [mapa](referencias/ash.md) |
| Criar ou mudar um gerador | [Geradores](spec/09-geradores.md), [ADR 0010](decisions/0010-geradores-primeiro.md) |
| Criar ou mudar um módulo do Hidra (`--with`) | [ADR 0021](decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md), [plano de modularização](plans/modularizacao.md), contrato `Hidra.Module` (`elixir/hidra/lib/hidra/module.ex`) |
| Adotar uma extensão do ecossistema Ash | [Módulos e extensões](spec/10-modulos.md), [ADR 0012](decisions/0012-modulos-como-extensoes-ash.md) |
| Mexer na CLI ou nos templates | [CLI e templates](spec/01-cli-e-templates.md), [ADR 0001](decisions/0001-igniter-para-arquivos-spark-para-regras.md) |
| Mexer em autorização | [RBAC](spec/02-rbac.md), [ADR 0003](decisions/0003-papeis-editaveis-e-catalogo-fixo.md) |
| Criar ou mudar regra de API | [Regras da API](spec/03-api.md), [ADR 0013](decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md) |
| Mexer em tenant ou criar resource num projeto com tenancy | [Multitenancy](spec/07-multitenancy.md), [ADR 0006](decisions/0006-multitenancy-opcional-por-atributo.md), [ADR 0022](decisions/0022-tenant-declarado-em-ash-explicito.md) |
| Mexer no template do admin ou criar telas de admin | [Admin](spec/08-admin.md), [ADR 0008](decisions/0008-admin-por-templates.md) |
| Mexer no template do front | [Front SvelteKit](spec/04-front-sveltekit.md), [ADR 0004](decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md) |
| Criar um comando ou mudar a saída de um | [Uso por IA](spec/06-uso-por-ia.md), [ADR 0005](decisions/0005-ia-como-usuario-principal.md) |
| Rodar os testes de um pacote | o README do pacote (`elixir/hidra*/README.md`); mudança em gerador ou template roda também os cenários com Docker do [`hidra_new`](../elixir/hidra_new/README.md) |
| Criar uma regra de lint | [Lint e `hidra.check`](spec/05-lint-e-check.md), [ADR 0002](decisions/0002-documentacao-no-codigo-e-regras-no-lugar-de-comentarios.md) |

## `spec/`

Especificação do framework, um arquivo por área. É o contrato do que vai ser construído.

- [00 — Visão geral](spec/00-visao-geral.md): objetivo, princípios, componentes, o que fica de fora.
- [01 — CLI e templates](spec/01-cli-e-templates.md): comandos, flags, árvore gerada.
- [02 — RBAC](spec/02-rbac.md): extensão Spark, gerador e runtime de permissões.
- [03 — Regras da API](spec/03-api.md): padrão AshJsonApi e contrato OpenAPI.
- [04 — Front SvelteKit](spec/04-front-sveltekit.md): BFF, SDK hey-api/Zod, login e área segura.
- [05 — Lint e `hidra.check`](spec/05-lint-e-check.md): catálogo de regras (inclusive o lint de estrutura `struct/*`) e formato das mensagens.
- [06 — Uso por IA](spec/06-uso-por-ia.md): o que torna o framework fácil para agentes; saída JSON, comandos, avaliação.
- [07 — Multitenancy](spec/07-multitenancy.md): modo com ou sem tenant, isolamento, papéis por tenant, regras `tenant/*`.
- [08 — Admin](spec/08-admin.md): templates do admin (LiveView ou SvelteKit), shell, páginas, `hidra.gen.admin`, regras `admin/*`.
- [09 — Geradores](spec/09-geradores.md): contrato, catálogo, plano (`hidra.plan`) e add-ons do `sv`.
- [10 — Módulos e extensões](spec/10-modulos.md): os dois sentidos de "módulo"; extensões do ecossistema adotadas (S3, jobs…) e o que o Hidra acrescenta.

## `decisions/`

ADRs: uma decisão por arquivo, com contexto, consequências e como verificar.

- [0001](decisions/0001-igniter-para-arquivos-spark-para-regras.md): Igniter gera arquivos do projeto; Spark gera regras repetitivas.
- [0002](decisions/0002-documentacao-no-codigo-e-regras-no-lugar-de-comentarios.md): documentação em `@moduledoc`; comentário de "por quê" vira teste ou regra.
- [0003](decisions/0003-papeis-editaveis-e-catalogo-fixo.md): papéis editáveis no banco, catálogo de permissões fixo no código.
- [0004](decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md): o front fala com o backend só pelo servidor (BFF).
- [0005](decisions/0005-ia-como-usuario-principal.md): o agente de IA é usuário principal do framework.
- [0006](decisions/0006-multitenancy-opcional-por-atributo.md): multitenancy opcional, sempre por atributo.
- [0007](decisions/0007-app-gerado-sempre-em-monorepo.md): o app gerado é sempre um monorepo `api/` + `web/`.
- [0008](decisions/0008-admin-por-templates.md): o admin é construído a partir de templates, nos dois modos.
- [0009](decisions/0009-repositorio-monorepo-e-distribuicao-via-git.md): o Hidra mora num monorepo (`elixir/`, `ts/`) e é distribuído via git.
- [0010](decisions/0010-geradores-primeiro.md): código padronizável sai de gerador; o modelo escolhe geradores.
- [0011](decisions/0011-documentacao-do-ash-como-fonte.md): toda peça cita a documentação do Ash na versão fixada.
- [0012](decisions/0012-modulos-como-extensoes-ash.md): módulos são extensões Ash, de preferência as existentes.
- [0013](decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md): regras de API na extensão `Hidra.Domain`; fronteira da web pelo Boundary.
- [0014](decisions/0014-ash-scope-no-lugar-de-helper-proprio.md): `Ash.Scope` no lugar de um helper próprio para ator e tenant.
- [0015](decisions/0015-usuario-unico-com-perfil-por-realm.md): um `User` para autenticar e um perfil por realm; `--users` vira `--realms`.
- [0016](decisions/0016-authorize-always-e-ator-de-sistema.md): ator de sistema e bypass das permissões reservadas (o `authorize :always` foi revisto).
- [0017](decisions/0017-autenticacao-senha-e-google.md): autenticação por senha e Google; actions de login como `internal`; auto-cadastro pelo Google só no realm `client`.
- [0018](decisions/0018-admin-liveview-acesso-e-componentes.md): admin LiveView com `admin_access`, saída sem acesso, `web_permissions` e componentes por alias.
- [0019](decisions/0019-nomes-de-realms-e-termos-do-admin.md): realms `backoffice` e `product`; termos do admin (Perfil de acesso, Aplicação, Criação/Edição).
- [0020](decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md): `hidra.new` só com `api/` por ora; `hidra.tidy` ajusta o código gerado para o Credo estrito.
- [0021](decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md): Hidra modular, com núcleo de lint e módulos opcionais (accounts, rbac, admin, tenant, api, audit) escolhidos no `hidra.new`.
- [0025](decisions/0025-modos-de-front-e-base-visual.md): front gerado em dois modos, `bff` (servidor guarda o token) e `public` (app estático com token e Channels), e base visual `--ui` (`shadcn`, `daisyui` ou `tailwind`).
- [0024](decisions/0024-cliente-typescript-ash-typescript-por-evidencia.md): cliente TypeScript pelo `ash_typescript`, decidido por spike; JSON:API para consumidores de fora.
- [0023](decisions/0023-api-utilizavel-rotas-geradas-e-login-com-token.md): `hidra.gen.resource --api` gera as rotas JSON:API; login pela API com token em `/api/auth`; o ator do AshJsonApi vem do `Hidra.Access.Plug`.
- [0022](decisions/0022-tenant-declarado-em-ash-explicito.md): tenant num pacote próprio; resource de tenant com a multitenancy do Ash escrita no resource, global com `tenancy do global "ADR-..." end`.

## `referencias/`

Mapas de documentação externa: onde consultar e quais páginas cada área do Hidra exige.

- [ash.md](referencias/ash.md): como consultar a documentação do Ash na versão fixada e as páginas por área.

## `plans/`

- [Roadmap](plans/roadmap.md): fases de construção, cada uma entregando valor sozinha.
- [Modularização](plans/modularizacao.md): núcleo de lint e módulos opcionais (fase 4b, concluída).
- [Front gerado](plans/front.md): fase 5, modos `bff` e `public` e base visual `--ui`.
- [Sessão nos sockets](plans/sessao-socket.md): revalidar a sessão nos Channels autenticados (em andamento).
- [Saída do Hidra](plans/eject.md): `mix hidra.eject` para o projeto deixar de depender do Hidra (pendente).

## `checkpoints/`

- [project-state.md](checkpoints/project-state.md): estado atual, próximo passo e questões em aberto.

## `CHANGELOG.md`

- [Changelog](CHANGELOG.md): mudanças por versão (tag `vX.Y.Z`) e o que trocar em projetos já gerados.
