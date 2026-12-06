# Projeto: variações do `mix hidra.new`

Flags (todas com padrão; o `mix hidra.new --questions` diz qual resposta liga qual flag):

| Flag | Valores | Padrão |
|---|---|---|
| `--with` | `accounts`, `rbac`, `admin`, `api`, `audit`, `tenant`, `typescript`, `ratelimit`, `storage` | `accounts,rbac,admin,api,audit` |
| `--front-mode` | `bff`, `public`, `none` | `bff` com accounts e api (ou typescript); senão `none` |
| `--ui` | `shadcn`, `daisyui`, `tailwind` | `shadcn` no bff, `tailwind` no public |
| `--realms` | tipos de conta | `backoffice,product` |
| `--auth` | `password`, `password,google` | `password` |
| `--db-port` | porta do Postgres | `5432` (use a do `preflight.sh`) |
| `--layout` | `monorepo` (Phoenix em `api/`), `single` (Phoenix na raiz) | `monorepo` |
| `--no-setup` | sem Docker, `ash.setup` e check no fim | com setup |

Módulos: `rbac` traz `accounts`; `admin` traz `accounts` e `rbac`. `tenant` é multitenancy por
atributo; `typescript` é o cliente TypeScript (ash_typescript, HTTP e socket); `ratelimit`
limita login e operações caras; `storage` é anexo de arquivo (Disk em dev, S3 em produção).

## Só a API

```bash
mix hidra.new servico --layout single --with accounts,api                # Phoenix na raiz, sem monorepo
mix hidra.new servico --with accounts,api --front-mode none              # em api/, num monorepo
```

No `--layout single` o padrão já é sem front; com `--front-mode bff|public`, o front nasce em
`web/` dentro do projeto. Um front depois, inclusive em outro repositório: [front.md](front.md).

## API, admin interno e cliente TypeScript (sem front SvelteKit)

```bash
mix hidra.new meu_app --layout single --with accounts,rbac,admin,api,typescript
cd meu_app
mix hidra.gen.resource Vendas.Pedido --attrs numero:string:required --api --rpc --yes
mix hidra.gen.admin Vendas.Pedido --yes      # telas no /admin (LiveView)
mix ash_typescript.codegen                    # priv/typescript/: ash_rpc.ts, tipos, zod
```

O cliente TypeScript nasce em `priv/typescript/`. Para um app próprio em outro repositório
(React, celular), aponte o destino e gere de novo:

```bash
mix hidra.typescript.output ../meu-app/src/lib/ash
mix ash_typescript.codegen
```

O app precisa de `zod`, `phoenix` e `@types/phoenix`; chama a API com o token do login
(`POST /api/auth/user/password/sign_in`) como `Authorization: Bearer`.

## O Hidra num projeto que já existe

Projeto Phoenix + Ash com o Igniter:

```bash
cd api   # ou a raiz do projeto Phoenix
mix hidra.install --with accounts,rbac,api --yes
mix hidra.check --format json
```

O `hidra.install` acrescenta os pacotes, a config (`config :hidra, modules`), o Credo com as
regras do Hidra e o que cada módulo instala; rodar de novo não muda o que já existe.

## Erros comuns

- `{"ok":false,"step":"postgres (docker compose)"}`: Docker parado ou porta ocupada; use a
  `db_port` do `preflight.sh`.
- `{"ok":false,"step":"módulos"}`: módulo desconhecido ou front sem accounts e api; a mensagem
  diz a correção.
- `{"ok":false,"step":"hidra.check"}`: o projeto foi criado mas um achado ficou; o `output`
  traz a regra e como corrigir (`mix hidra.explain <regra>`).
