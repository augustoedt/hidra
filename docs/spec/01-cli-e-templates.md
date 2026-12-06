# 01 — CLI e templates

## Ponto de entrada

```bash
mix archive.install git https://…/hidra.git sparse elixir/hidra_new   # uma vez
mix hidra.new meu_app --with accounts,rbac,admin,api,audit --realms backoffice,product
```

Estado (2026-12-01): `mix hidra.new` implementado no archive `elixir/hidra_new`, por enquanto
só com `api/` (o `web/` entra na fase 5). Opções, ordem dos passos e o ajuste do código gerado:
[ADR 0020](../decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md); módulos:
[ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md). A lista
completa de opções está em `mix help hidra.new`.

O app gerado é **sempre um monorepo**: um repositório com o backend em `api/` e o front em `web/`
([ADR 0007](../decisions/0007-app-gerado-sempre-em-monorepo.md)). Não existe opção para gerar
repositórios separados.

`mix hidra.new` faz, nesta ordem:

1. Cria `meu_app/` com `git init`, a raiz do monorepo (`AGENTS.md`, `README.md`, `docs/`,
   `docker-compose.yml`), citando só os módulos escolhidos.
2. `mix igniter.new api --app meu_app --with phx.new` dentro de `meu_app/`, com as opções fixas do
   Phoenix e só as dependências dos módulos escolhidos.
3. Acrescenta os pacotes do Hidra: `hidra` e um por módulo escolhido (`hidra_accounts`...).
4. Roda `mix hidra.install --with <módulos>`.
5. Com `accounts` e `api` (ou `typescript`), gera o `web/` pelo `mix hidra.gen.web` no modo e na
   base pedidos ([04](04-front-sveltekit.md)) e, com `typescript`, roda o `ash_typescript.codegen`
   para dentro dele. Precisa do Bun; `--front-mode none` pula.
6. Sobe o Postgres pelo `docker-compose.yml` gerado, roda `mix ash.setup`, o seed, o `hidra.tidy`
   e o `mix hidra.check` (com o `web/`: check, lint e testes do front). O projeto nasce passando em
   todas as regras.

O comando não faz perguntas. Tudo é flag com valor padrão, e por isso pode rodar sem terminal
interativo (agente, CI). Essa é a diferença em relação às skills atuais, que dependem de
responder prompts do `sv` e do Igniter.

## Flags

| Flag | Valores | Padrão | Efeito |
|---|---|---|---|
| `--with` | lista: `accounts`, `rbac`, `admin`, `api`, `audit`, `tenant`, `typescript` | `accounts,rbac,admin,api,audit` | Módulos do Hidra. Cada um traz o próprio pacote e as próprias dependências (`accounts` → `ash_authentication`; `admin` → `ash_authentication_phoenix`; `api` → `ash_json_api`; `audit` → `ash_paper_trail`); `rbac` traz `accounts`, e `admin` traz `accounts` e `rbac`. `tenant` liga a multitenancy por atributo e as regras `tenant/*` ([07](07-multitenancy.md)); `typescript`, o cliente TypeScript ([04](04-front-sveltekit.md#cliente-typescript)). |
| `--realms` | lista de átomos | `backoffice,product` | Tipos de conta. Gera um `User` único para autenticação e um perfil por realm com os campos próprios (`BackofficeProfile`, `ProductProfile`), cada realm com os próprios papéis ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)). |
| `--auth` | `password`, `google` | `password` | Estratégias de login ([ADR 0017](../decisions/0017-autenticacao-senha-e-google.md)). |
| `--hidra-path` | caminho | (GitHub) | Usa um checkout local do Hidra (testes do próprio Hidra). |
| `--db-port` | porta | `5432` | Porta do Postgres no `docker-compose.yml`. |
| `--app` | atom | derivado do nome | Nome do app OTP. |
| `--no-setup` | — | com setup | Pula o Docker, o `ash.setup` e o `hidra.check` do fim (projeto criado sem banco). |
| `--admin` | `liveview`, `api` | `liveview` | (Fase 5) Template do admin ([08](08-admin.md)); hoje só `liveview`. |
| `--front-mode` | `bff`, `public`, `none` | `bff` (com accounts e api/typescript) | Gera o `web/` SvelteKit ([ADR 0025](../decisions/0025-modos-de-front-e-base-visual.md)): `bff` com o token em cookie httpOnly, `public` estático com o token no cliente. Sem accounts e api, o padrão é `none`. |
| `--ui` | `shadcn`, `daisyui`, `tailwind` | `shadcn` no `bff`, `tailwind` no `public` | Base visual das telas geradas. |
| `--layout` | `monorepo`, `single` | `monorepo` | `single` põe o Phoenix na raiz, com `AGENTS.md`, `docs/` e `docker-compose.yml` junto do `mix.exs`, e o front pedido em `web/` dentro dele; nele, o padrão do `--front-mode` é `none` ([ADR 0026](../decisions/0026-layout-single-alem-do-monorepo.md)). |

Extensões do ecossistema que não são módulos do Hidra (AshOban, AshStateMachine, AshAi...)
entram pelo instalador de cada uma (`mix igniter.install ash_oban`); o catálogo e o que o Hidra
acrescenta a elas estão em [10](10-modulos.md).

As versões ficam fixadas no pacote `hidra` (uma matriz por versão do framework) e são
atualizadas por release, nunca resolvidas na hora da geração.

## Árvore gerada (`--realms backoffice,product --front-mode bff`)

```
meu_app/                           raiz do monorepo, um repositório git
├── AGENTS.md                      bloco do hidra + regras do Ash, Phoenix e SvelteKit
├── README.md
├── docs/                          um índice, um checkpoint e os ADRs do produto inteiro
├── docker-compose.yml             Postgres; nome do banco lido de api/config/dev.exs
├── .claude/settings.json          hook do agente (lint do arquivo editado)
├── api/                           Phoenix/Ash
│   └── (árvore abaixo)
└── web/                           SvelteKit (ver 04-front-sveltekit.md): login, sessão, área segura,
                                   testes Vitest e e2e/ (Playwright)
```

Dentro de `api/`:

```
api/
├── priv/openapi.json              contrato versionado, lido por web/
├── lib/meu_app/
│   ├── access/
│   │   ├── permission.ex          catálogo (Ash.Type.Enum), do projeto
│   │   └── role.ex                resource Role, do projeto
│   ├── accounts.ex                domain com code interfaces
│   ├── accounts/user.ex          autenticação, realm, papel, campos comuns
│   ├── accounts/backoffice_profile.ex
│   └── accounts/product_profile.ex
├── lib/meu_app_web/
│   ├── live/admin/                shell, dashboard vazio, papéis e contas (template de 08-admin.md)
│   ├── controllers/session_controller.ex   GET e DELETE /api/session (sessão e logout)
│   └── router.ex                  pipelines com Hidra.Access.Plug e on_mount
├── test/meu_app/access/           cobertura do catálogo, escalada, revogação
└── .credo.exs                     com os checks do hidra ligados
```

## Comandos

A ajuda completa de cada um está em `mix help <comando>`; o catálogo de geradores em JSON, em
`mix hidra.gen --list --format json`.

| Comando | Módulo | O que faz |
|---|---|---|
| `mix hidra.install --with a,b` | núcleo | Aplica o padrão a um projeto Phoenix/Ash existente: Credo, formatter, Ash, Boundary e o instalador de cada módulo. Idempotente, sem prompt. |
| `mix hidra.accounts.install`, `hidra.rbac.install`, `hidra.admin.install`, `hidra.tenant.install`, `hidra.typescript.install` | cada módulo | Instaladores dos módulos, chamados pelo `hidra.install`. |
| `mix hidra.gen.domain Nome` | núcleo | Domain com `Hidra.Domain`, `:ash_domains` e as exports do Boundary. |
| `mix hidra.gen.resource Dominio.Nome [--attrs ...] [--label rótulo] [--api]` | núcleo | Resource com read paginada, code interface e teste de acesso. Com `--api` (módulo api), as rotas JSON:API no domain e o teste delas ([03](03-api.md#expor-um-resource-e-autenticar-o-cliente)); com `--rpc` (módulo typescript), as funções TypeScript das actions e o teste do RPC. Com rbac, `Hidra.Resource`, bloco `permissions` e permissões no catálogo; sem ele, policy Ash comum. Com tenant, exige `--tenant [--unit]` ou `--global "ADR-NNNN"` e gera o teste de isolamento. |
| `mix hidra.gen.action Dominio.Nome acao --type tipo` | núcleo (+rbac) | Action, `define` no domain e, com rbac, a linha no bloco `permissions` (`--permission`, `--public` ou `--own`). |
| `mix hidra.gen.permission nome "Descrição" [--area Nome]` | rbac | Permissão no catálogo. |
| `mix hidra.gen.admin Dominio.Nome [--nav Rótulo]` | admin | Páginas do admin para o resource, item no menu e teste de acesso ([08](08-admin.md)). |
| `mix hidra.gen.audit Dominio.Nome` | audit | AshPaperTrail no resource. |
| `mix hidra.plan validate\|apply plano.json` | núcleo | Vários geradores de uma vez ([09](09-geradores.md#plano)). |
| `mix hidra.openapi [--check]` | api | Grava ou confere `priv/openapi.json` ([03](03-api.md#contrato-versionado)). |
| `mix hidra.check` | núcleo | Roda todas as verificações ([05](05-lint-e-check.md#mix-hidracheck)). `--changed` só nos arquivos alterados; `--format json` para agentes. |
| `mix hidra.info` | núcleo | Domains, resources, actions, permissões e realms. `--format json`. |
| `mix hidra.explain <regra>` | núcleo | Texto completo de uma regra, com exemplo errado e certo. `--list` só as dos módulos ligados. |
| `mix hidra.tidy`, `mix hidra.boundary.install`, `mix hidra.hook claude` | núcleo | Ajuste do código de terceiros para o Credo estrito, Boundary, hook do agente. |

Previstos e ainda não implementados: `hidra.gen.web`, `hidra.gen.page`, `hidra.gen.integration`,
`hidra.gen.eject` e `hidra.upgrade` ([09](09-geradores.md)).

## Exigências de implementação

- Todos os geradores usam Igniter (`Igniter.Project.Module`, `Igniter.Code.*`), nunca
  templates de string sobre arquivos existentes.
- Rodar um gerador duas vezes não muda nada na segunda vez.
- Todo comando aceita `--yes` e `--dry-run`, roda sem TTY e nunca abre prompt ([06](06-uso-por-ia.md)).
- Cada gerador tem um teste que gera um projeto em diretório temporário e roda `mix hidra.check` nele.
- `sv create` roda com `--types ts`, e o template do front só tem arquivos `.ts` e `.svelte` com `lang="ts"`.
- `sv create` e o hey-api são chamados com versões fixadas. Os nomes dos arquivos gerados
  pelo hey-api são confirmados na versão fixada, não supostos.
