# hidra (Elixir)

Biblioteca do Hidra para projetos Phoenix + Ash: checks Credo, a extensão `Hidra.Domain`
(verifiers das regras de API), `mix hidra.check`, `mix hidra.explain` e o hook de agente. A especificação está em [`../../docs`](../../docs/README.md).

## Instalação

```elixir
# mix.exs
{:hidra, git: "https://github.com/augustoedt/hidra.git", sparse: "elixir/hidra"},
{:boundary, "~> 0.12", runtime: false}

# project/0
compilers: [:boundary] ++ Mix.compilers()
```

```elixir
# config/config.exs: as ferramentas do Ash tratam `use Hidra.Resource` como resource
config :meu_app, base_resources: [Hidra.Resource]

# cada resource
use Hidra.Resource, domain: MeuApp.Accounts, data_layer: AshPostgres.DataLayer
```

```elixir
# cada domain
use Ash.Domain, otp_app: :meu_app, extensions: [AshJsonApi.Domain, AshPhoenix, Hidra.Domain]
use Boundary, deps: [], exports: []
```

A DSL do Hidra fica sem parênteses com `import_deps: [:hidra]` no `.formatter.exs`.

A fronteira completa (módulo raiz e web) está em
[05](../../docs/spec/05-lint-e-check.md#fronteiras-boundary). A dependência vale para todos os
ambientes porque `Hidra.Domain` aparece no `use Ash.Domain`. Com Ash 3.38, o projeto precisa de
`config :ash, default_string_length_count: :codepoints` e
`config :ash, policies: [no_filter_static_forbidden_reads?: false]` (leitura sem permissão vira
lista vazia), e policies precisam de um SAT solver
(`picosat_elixir` ou `simple_sat`).

```elixir
# .credo.exs
%{configs: [%{name: "default", plugins: [{Hidra.Credo, []}]}]}
```

## Comandos

- `mix hidra.install [--realms backoffice,product] [--auth password,google] --yes`: contas, papéis,
  permissões, scope e plug num projeto Phoenix/Ash (precisa do `igniter` nas deps de dev)

- `mix hidra.check [--changed] [--format json] [--only a,b] [--skip a,b]`
- `mix hidra.explain <regra> | --list`
- `mix hidra.info [--format json] [--resource Nome] [--full]`: resumo do projeto (resources, actions e a permissão de cada uma); `--full` devolve o `Ash.Info.Manifest` completo
- `mix hidra.hook claude`: hook `PostToolUse` do Claude Code (`mix help hidra.hook`)

## Desenvolvimento

```bash
mix test                          # unidade
mix test --include integration    # gera projetos (um com Ash, AshJsonApi e Boundary) e roda hidra.check e o hook
mix hidra.check                   # o pacote passa nas próprias regras
```
