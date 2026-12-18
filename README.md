# Hidra

Framework para padronizar aplicações fullstack **Phoenix + Ash** com frontend **SvelteKit**.
Uma CLI gera o projeto a partir de templates configuráveis. Um conjunto de regras (lint,
verifiers Spark e checagens de CI) mantém o código dentro do padrão depois da geração.

> **Status:** backend pronto, com um núcleo de lint e módulos opcionais
> ([ADR 0021](docs/decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)). O front
> SvelteKit sai junto, em dois modos ([ADR 0025](docs/decisions/0025-modos-de-front-e-base-visual.md)).

## Começar um projeto

```bash
mix archive.install git https://github.com/augustoedt/hidra.git sparse elixir/hidra_new
mix hidra.new meu_app                                    # padrão: accounts, rbac, admin, api, audit e web/ (bff, shadcn)
mix hidra.new app --front-mode public --ui daisyui       # front estático, token no cliente (Capacitor)
mix hidra.new servico --with accounts,api --front-mode none   # só API e autenticação (login com token)
mix hidra.new loja --with accounts,rbac,admin,audit      # sem API JSON
mix hidra.new saas --with accounts,rbac,admin,tenant     # multitenant
```

O projeto nasce como monorepo (`api/` e, com contas e API, `web/` SvelteKit), com Postgres pelo
Docker e passando no `mix hidra.check`. O front precisa do Bun.
Num projeto Phoenix/Ash que já existe: `mix hidra.install --with <módulos> --yes`.

## Skill para agentes

[`skills/hidra`](skills/hidra/SKILL.md) ensina um agente a usar o Hidra, de dois jeitos:

- **Executar:** do zero até o sistema rodando. Confere e instala o que falta
  (`scripts/preflight.sh`), pergunta ao usuário pelo catálogo do Hidra, roda o `mix hidra.new`,
  sobe a API e o front e entrega as URLs.
- **Consultar:** um orquestrador lê só o contrato dos comandos
  ([`references/comandos.md`](skills/hidra/references/comandos.md): entradas, saída JSON,
  códigos de saída) e monta o próprio plano.

Instalação: aponte a pasta de skills do seu agente para `skills/hidra` deste repositório (um
`git pull` atualiza a skill). No Claude Code:

```bash
git clone https://github.com/augustoedt/hidra.git ~/hidra
ln -s ~/hidra/skills/hidra ~/.claude/skills/hidra
```

As regras de uso dentro da skill são cópias das do pacote `hidra`; um teste do pacote falha se
elas se separarem.

## Módulos

| Módulo (`--with`) | O que traz | Exige | Pacote |
|---|---|---|---|
| núcleo (sempre) | lint (`hidra.check`, Credo, Boundary, regras `ash/*`, `api/*`, `struct/*`), geradores (`hidra.gen.*`, `hidra.plan`) | — | [`elixir/hidra`](elixir/hidra/README.md) |
| `accounts` | autenticação, `User`, realms e perfis | — | [`elixir/hidra_accounts`](elixir/hidra_accounts/README.md) |
| `rbac` | perfis de acesso, catálogo de permissões, bloco `permissions` | `accounts` | [`elixir/hidra_rbac`](elixir/hidra_rbac/README.md) |
| `admin` | admin LiveView (painel, perfis de acesso, contas, telas por resource) | `accounts`, `rbac` | [`elixir/hidra_admin`](elixir/hidra_admin/README.md) |
| `tenant` | multitenancy por atributo, unidade opcional, regras `tenant/*` | — | [`elixir/hidra_tenant`](elixir/hidra_tenant/README.md) |
| `api` | JSON:API e contrato `openapi.json` | — | `elixir/hidra` |
| `audit` | auditoria com AshPaperTrail | — | `elixir/hidra` |
| `typescript` | cliente TypeScript pelo `ash_typescript`: funções tipadas por action, pelo HTTP com token e por Channel | — | `elixir/hidra` |
| `storage` | arquivos anexados (`ash_storage`, do GitHub fixado num commit): `hidra.gen.attachment`, Disk em dev, Test nos testes, S3 em produção, actions de anexo no bloco `permissions` | — | `elixir/hidra` |
| `ratelimit` | limite de chamadas por action (`ash_rate_limiter`): login, cadastro e troca de senha limitados por email e IP (regra `ratelimit/auth-limited`), `--rate-limit 30/min` nos geradores, 429 na API e aviso no front | — | `elixir/hidra` |

O `mix hidra.new` está no archive [`elixir/hidra_new`](elixir/hidra_new/README.md).

## Por que existe

As skills de scaffold (`scaffold-phoenix-ash`, `scaffold-sveltekit`) descrevem passos que um
agente interpreta a cada execução. As regras que elas trazem não precisam de julgamento,
então viram código: geradores determinísticos e checagens que falham quando o padrão é
violado. Toda correção que um humano faz num agente vira uma regra nova.

## Comece por

1. [Índice da documentação](docs/README.md)
2. [Visão geral da especificação](docs/spec/00-visao-geral.md)
3. [Estado atual e próximo passo](docs/checkpoints/project-state.md)
4. [Changelog](docs/CHANGELOG.md): versões e o que mudar em projetos já gerados
