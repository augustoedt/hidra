# hidra (Elixir)

Núcleo do Hidra para projetos Phoenix + Ash: o lint (`mix hidra.check`, checks Credo, a extensão
`Hidra.Domain`, Boundary), os geradores (`hidra.gen.*`, `hidra.plan`), o `mix hidra.install` e os
módulos `api` e `audit`. Os outros módulos são pacotes próprios (`hidra_accounts`, `hidra_rbac`,
`hidra_admin`, `hidra_tenant`), escolhidos com `--with`
([ADR 0021](../../docs/decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)). A
especificação está em [`../../docs`](../../docs/README.md).

## Instalação

Projeto novo: `mix hidra.new` (archive em `elixir/hidra_new`). Projeto existente:

```elixir
# mix.exs: o núcleo e um pacote por módulo escolhido
{:hidra, github: "augustoedt/hidra", sparse: "elixir/hidra", override: true},
{:hidra_accounts, github: "augustoedt/hidra", sparse: "elixir/hidra_accounts", override: true},
{:hidra_rbac, github: "augustoedt/hidra", sparse: "elixir/hidra_rbac", override: true},
{:igniter, "~> 0.8", only: [:dev, :test]}
```

```bash
mix deps.get
mix hidra.install --with accounts,rbac --yes
```

O `override: true` é necessário porque os pacotes se declaram entre si por caminho
(`path: "../hidra"`). O `hidra.install` configura o Credo (`Hidra.Credo`), o formatter, o Ash
(`default_string_length_count`, `no_filter_static_forbidden_reads?: false`), o Boundary e
`config :hidra, modules`, e chama o instalador de cada módulo. Módulo pedido sem o pacote dá erro
com a linha do `mix.exs`.

## Comandos

Cada um tem a ajuda completa em `mix help <comando>`; todos rodam sem prompt.

| Comando | Para quê |
|---|---|
| `mix hidra.install --with a,b --yes` | instala o núcleo e os módulos |
| `mix hidra.check [--changed] [--format json]` | roda todas as verificações |
| `mix hidra.explain <regra>` ou `--list [--all]` | texto completo de uma regra |
| `mix hidra.info [--format json] [--resource Nome]` | resources, actions e a permissão de cada uma |
| `mix hidra.gen --list --format json` | catálogo dos geradores ligados |
| `mix hidra.gen.domain`, `hidra.gen.resource`, `hidra.gen.action`, `hidra.gen.integration`, `hidra.gen.attachment` (storage), `hidra.gen.audit` | geradores do núcleo |
| `mix hidra.plan validate` ou `apply plano.json` | vários geradores de uma vez |
| `mix hidra.openapi [--check]` | contrato `priv/openapi.json` (módulo `api`) |
| `mix hidra.boundary.install`, `mix hidra.tidy`, `mix hidra.hook claude` | Boundary, ajuste do código de terceiros para o Credo estrito, hook do agente |

## Desenvolvimento

```bash
mix test                          # unidade
mix test --include integration    # gera projetos reais e roda o hidra.check neles
mix credo --strict
```
