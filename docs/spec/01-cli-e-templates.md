# 01 — CLI e templates

## Ponto de entrada

```bash
mix archive.install git https://…/hidra.git sparse elixir/hidra_new   # uma vez
mix hidra.new meu_app --admin liveview --realms backoffice,product --front svelte
```

Estado (2026-11-28): `mix hidra.new` implementado no archive `elixir/hidra_new`, por enquanto
só com `api/` (o `web/` entra na fase 5). Opções, ordem dos passos e o ajuste do código gerado:
[ADR 0020](../decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md).

O app gerado é **sempre um monorepo**: um repositório com o backend em `api/` e o front em `web/`
([ADR 0007](../decisions/0007-app-gerado-sempre-em-monorepo.md)). Não existe opção para gerar
repositórios separados.

`mix hidra.new` faz, nesta ordem:

1. Cria `meu_app/` com `git init`, a raiz do monorepo (`AGENTS.md`, `README.md`, `docs/`,
   `docker-compose.yml`).
2. `mix igniter.new api --app meu_app --with phx.new` dentro de `meu_app/`, com as opções fixas do Phoenix.
3. Instala as dependências base via Igniter (lista abaixo) e o pacote `hidra`.
4. Roda `mix hidra.install` com as flags recebidas.
5. Se `--front svelte`, roda `sv create web` com a versão fixada e aplica o template do front
   pelos add-ons do `@hidra/sv` ([04](04-front-sveltekit.md), [09](09-geradores.md#add-ons-do-sv)).
6. Sobe o Postgres pelo `docker-compose.yml` gerado, roda `mix ash.setup` e `mix hidra.check`.
   O projeto nasce passando em todas as regras.

O comando não faz perguntas. Tudo é flag com valor padrão, e por isso pode rodar sem terminal
interativo (agente, CI). Essa é a diferença em relação às skills atuais, que dependem de
responder prompts do `sv` e do Igniter.

## Flags

| Flag | Valores | Padrão | Efeito |
|---|---|---|---|
| `--with` | lista: `accounts`, `rbac`, `admin`, `api`, `audit` | todos | Módulos do Hidra ([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)): cada um instala só as próprias dependências (`accounts` → `ash_authentication`; `admin` → `ash_authentication_phoenix`; `api` → `ash_json_api`; `audit` → `ash_paper_trail`); `rbac` traz `accounts`, e `admin` traz `accounts` e `rbac`. |
| `--admin` | `liveview`, `api` | `liveview` | Escolhe o template do admin ([08](08-admin.md)). `liveview`: shell e páginas em Phoenix LiveView. `api`: sem LiveView de produto; o mesmo shell e as mesmas páginas no SvelteKit, em `web/src/routes/(app)/admin/`. |
| `--realms` | lista de átomos | `backoffice,product` | Tipos de conta. Gera um `User` único para autenticação e um perfil por realm com os campos próprios (`BackofficeProfile`, `ProductProfile`), cada realm com os próprios papéis ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)). |
| `--tenancy` | `none`, `attribute` | `none` | `attribute`: multitenancy por `tenant_id`, com o resource `Tenant`, plug de tenant, testes de isolamento e as regras `tenant/*` ligadas ([07](07-multitenancy.md)). |
| `--front` | `svelte`, `none` | `svelte` | `svelte`: gera `web/` no monorepo. `none`: só `api/`; o front pode ser acrescentado depois com `mix hidra.gen.web`. |
| `--with` | lista: `oban`, `state_machine`, `events`, `ai`, `storage`, `live_debugger` | `oban,live_debugger` | Módulos opcionais ([10](10-modulos.md)). Hoje a skill instala todas sempre. |
| `--app` | atom | derivado do nome | Nome do app OTP. |

**Dependências base** (sempre instaladas): `ash`, `ash_phoenix`, `ash_postgres`, `ash_json_api`,
`ash_authentication`, `ash_authentication_phoenix`, `ash_paper_trail`, `ash_admin` (só dev),
`usage_rules`, `credo`, `boundary`.

As versões ficam fixadas no pacote `hidra` (uma matriz por versão do framework) e são
atualizadas por release, nunca resolvidas na hora da geração.

## Árvore gerada (`--admin liveview --realms backoffice,product --front svelte`)

```
meu_app/                           raiz do monorepo, um repositório git
├── AGENTS.md                      bloco do hidra + regras do Ash, Phoenix e SvelteKit
├── README.md
├── docs/                          um índice, um checkpoint e os ADRs do produto inteiro
├── docker-compose.yml             Postgres; nome do banco lido de api/config/dev.exs
├── .claude/settings.json          hook do agente (lint do arquivo editado)
├── api/                           Phoenix/Ash
│   └── (árvore abaixo)
└── web/                           SvelteKit (ver 04-front-sveltekit.md)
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
│   ├── controllers/session_controller.ex   GET/POST/DELETE /api/session para o BFF
│   └── router.ex                  pipelines com Hidra.Access.Plug e on_mount
├── test/meu_app/access/           cobertura do catálogo, escalada, revogação
└── .credo.exs                     com os checks do hidra ligados
```

## Comandos

| Comando | O que faz |
|---|---|
| `mix hidra.install [--realms a,b] [--auth password,google]` | Aplica o padrão a um projeto Phoenix/Ash existente: contas, papéis, permissões, scope e plug ([02](02-rbac.md#gerado-uma-vez-pelo-hidrainstall)). Idempotente; mostra o diff do Igniter antes de gravar, sem prompt. |
| `mix hidra.gen.domain Nome` | Domain com `json_api`, a seção de code interfaces e o registro em `config.exs`. |
| `mix hidra.gen.resource Domain.Nome --realm internal [--tenant \| --global "ADR-NNNN"]` | Resource com `use Hidra.Resource`, bloco `permissions`, read action paginada, code interface no domain e teste de acesso; com tenancy ligada, também o teste de isolamento. |
| `mix hidra.gen.admin Domain.Nome [--pages index,show,form]` | Páginas do admin para o resource, no modo configurado, com item no menu e teste de acesso ([08](08-admin.md)). `hidra.gen.admin.eject <página>` copia o template para o projeto sobrescrever. |
| `mix hidra.gen.web` | Acrescenta `web/` a um monorepo gerado com `--front none`. |
| `mix hidra.gen.permission nome_da_permissao "Descrição"` | Adiciona ao catálogo e mostra onde a permissão ainda não é usada. |
| `mix hidra.openapi` | Grava `priv/openapi.json` a partir do AshJsonApi ([03](03-api.md#contrato-versionado)). |
| `mix hidra.check` | Roda todas as verificações ([05](05-lint-e-check.md#mix-hidracheck)). `--changed` só nos arquivos alterados; `--format json` para agentes. |
| `mix hidra.info` | Lista domains, resources, actions, permissões, rotas e realms. `--format json`. |
| `mix hidra.explain <regra>` | Texto completo de uma regra, com exemplo errado e certo. |
| `mix hidra.upgrade` | Aplica as mudanças de uma versão nova do framework via `igniter.upgrade`. |

## Exigências de implementação

- Todos os geradores usam Igniter (`Igniter.Project.Module`, `Igniter.Code.*`), nunca
  templates de string sobre arquivos existentes.
- Rodar um gerador duas vezes não muda nada na segunda vez.
- Todo comando aceita `--yes` e `--dry-run`, roda sem TTY e nunca abre prompt ([06](06-uso-por-ia.md)).
- Cada gerador tem um teste que gera um projeto em diretório temporário e roda `mix hidra.check` nele.
- `sv create` roda com `--types ts`, e o template do front só tem arquivos `.ts` e `.svelte` com `lang="ts"`.
- `sv create` e o hey-api são chamados com versões fixadas. Os nomes dos arquivos gerados
  pelo hey-api são confirmados na versão fixada, não supostos.
