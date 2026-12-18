# 05 — Lint e `hidra.check`

## Onde cada regra mora

| Mecanismo | Quando roda | Use para |
|---|---|---|
| **Desenho da API ou da estrutura** | Sempre | Tornar o erro impossível. É a primeira opção. |
| **Verifier Spark** | Compilação | Regras sobre a DSL do Ash: policies, actions, json_api |
| **Boundary** | Compilação | Quem pode depender de quem entre módulos |
| **Credo check** | `hidra.check`, editor | Regras sobre código Elixir comum |
| **ESLint** | `hidra.check`, editor | Regras do front |
| **Teste gerado** | `mix test` | O que depende de runtime (revogação, escalada) |

## Fronteiras (Boundary)

Decidido por [ADR 0013](../decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md).

```elixir
# mix.exs
compilers: [:boundary] ++ Mix.compilers()

defmodule MeuApp do
  use Boundary, deps: [], exports: [Accounts]           # os domains
end

defmodule MeuApp.Accounts do
  use Ash.Domain, otp_app: :meu_app, extensions: [AshJsonApi.Domain, AshPhoenix, Hidra.Domain]
  use Boundary, deps: [], exports: []                    # resources ficam internos
end

defmodule MeuAppWeb do
  use Boundary, deps: [MeuApp], exports: [Endpoint]
end
```

A web chama a code interface dos domains. Referenciar um resource (até um `%User{}`) ou o
`Repo` na web é aviso do Boundary, que o `hidra.check` transforma em
`boundary/forbidden-reference`. Formulários usam `MeuApp.Accounts.form_to_create_user/1`, gerado
pela extensão `AshPhoenix` no domain. Em projeto com domains Ash, falta do compilador `:boundary`
é `check/boundary-config`. O `hidra.install` liga o Boundary (`mix hidra.boundary.install`), e o
`hidra.gen.domain` e o `hidra.gen.resource` registram o domain novo nas exports; o desenho
aplicado, com as exceções (Scope, User, catálogo, senders), está no
[ADR 0013](../decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md#desdobramento-2026-11-28-o-hidrainstall-liga-o-boundary).
`Ash.Query` na web continua coberto pelo Credo (`ash/no-ash-in-web`).

## Regras por módulo

Cada regra pertence a um módulo do Hidra ([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)):
`rbac/*` ao `rbac`; as regras de rota JSON:API e do contrato (`api/routes-in-domain`,
`api/index-paginated`, `api/no-aggregates-in-bulk-routes`, `api/authorizer-required`,
`api/explicit-public-fields`, `api/contract-versioned`, `check/openapi-config`) ao `api`; o resto
ao núcleo, incluindo `ash/resource-authorized` (resource sem authorizer; antes
`rbac/resource-authorized`). Cada módulo declara as próprias regras em `rules/0` (`Hidra.Module`). O projeto liga módulos com `config :hidra, modules: [...]` (sem a config, todos);
`mix hidra.explain --list` mostra só as regras ligadas e `--all` todas, com o módulo; a etapa
`openapi` do `hidra.check` fica `skipped` sem o módulo `api`.

## Catálogo inicial (backend)

| ID | Regra | Mecanismo | Motivo |
|---|---|---|---|
| `ash/no-ash-in-web` | LiveView e controller não chamam `Ash.*` nem montam `Ash.Query`/`Ash.Changeset`. Para `Ash.get!`, o "Como corrigir" aponta `define :get_user, action: :read, get_by: [:id]` (ajuste de texto previsto na fase 3) | Credo + Boundary | Telas consultando resources direto, sem policy de domain |
| `ash/no-authorize-false-in-web` | `authorize?: false` proibido em `*_web/` | Credo | Padrão |
| `ash/no-system-actor-in-web` | `Hidra.Access.system_actor/0` e `Hidra.Actor.system/0` proibidos em `*_web/` (valem o mesmo que `authorize?: false`) | Credo | Snapshot de Channel lido com o ator de sistema |
| `ash/actor-from-session` | Em `*_web/`, `actor:` não é mapa ou struct literal nem vem de `params`/`payload` (heurística) | Credo | Comando de Channel com o ator montado do payload |
| `accounts/channel-revalidates` | Com o módulo `accounts`, todo `handle_in/3` de Channel em `*_web/` chama `SocketSession.revalidate/1` (direto ou por função do módulo; heurística) | Credo | Socket autenticado só no connect agia depois do logout |
| `ash/no-role-check-in-policy` | Policy não compara papel | Verifier (`NoRoleCheck`) | Comparar papel (`^actor(:role) == :admin`) ignora o catálogo de permissões |
| `ash/no-transaction-in-product` | `Ash.transaction` proibido fora de `lib/*/changes/`; o erro sugere uma action com `after_action` | Credo | Transação montada na mão deixa dados pela metade quando um passo falha |
| `api/*` | Regras da API | Verifier (`Hidra.Domain`) | Ver [03](03-api.md#regras) |
| `rbac/*` | Toda action com permissão do catálogo ou `public`; sem checagem de papel em policy; realm e authorizer configurados | Verifier (`Hidra.Dsl.Permissions`) | Ver [02](02-rbac.md#extensão-hidradslpermissions) |
| `boundary/forbidden-reference` | A web referencia só os domains, nunca resources, `Repo` ou módulos internos | Boundary | Telas presas à estrutura interna do domain |
| `ash/generic-action-needs-policy` | Generic action tem policy própria quando o resource usa um filter check como catch-all | Verifier | Filter check não se aplica a generic action e a chamada quebra |
| `web/no-id-generation` | `Ecto.UUID.generate`/`Ash.UUID.generate` proibidos na web | Credo | Identificador gerado na tela, fora da action |
| `web/date-format` | `Calendar.strftime` proibido na web; use `DateFormat` | Credo | Datas exibidas em UTC em vez do fuso do usuário |
| `docs/no-silent-disable` | `# credo:disable` sem `ADR-NNNN` na mesma linha | Credo + varredura própria do `hidra.check` | [ADR 0002](../decisions/0002-documentacao-no-codigo-e-regras-no-lugar-de-comentarios.md) |
| `docs/todo-needs-issue` | `# TODO` sem link para issue ou `docs/issues/` | Credo | ADR 0002 |
| `docs/moduledoc-required` | Todo módulo em `lib/` tem `@moduledoc` (pode ser `false` em módulos internos) | Credo (check nativo, ligado) | ADR 0002 |

Regras do front: [04](04-front-sveltekit.md#regras-do-front). Regras da API: [03](03-api.md#regras).
Regras de tenant (só com tenancy ligada): [07](07-multitenancy.md#regras-ligadas-com-o-módulo-tenant).
Regras do admin (`admin/*`): [08](08-admin.md#regras).

## Lint de estrutura (`struct/*`)

Para o pedido "crie um blog" não terminar em código fora do padrão Ash
([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)). Regras do
núcleo, checks do Credo (aparecem a cada arquivo editado pelo agente e no `hidra.check`). Valem só
em app Ash (`ash_domains` no `config/config.exs`) e só no código de negócio (`lib/<app>/`, fora da
web e de `lib/mix/`). O lint confere a forma do resultado, não prova que um gerador foi usado; a
correção aponta o gerador certo.

| ID | Acusa | Correção |
|---|---|---|
| `struct/no-ecto-schema` | `use Ecto.Schema` | `mix hidra.gen.resource` |
| `struct/no-repo-outside-ash` | Chamada a `*.Repo`, `Ecto.Query`, `Ecto.Multi` ou `Ecto.Adapters.SQL` (o próprio repo fica de fora) | uma action e a code interface |
| `struct/known-module-kind` | Módulo que não é do ecossistema Ash (`use Ash*`, `use Hidra*`, `defimpl Ash.*`, `@behaviour Ash.*`), nem Spark, Reactor, `Application`, `Swoosh.Mailer`, `Oban.Worker` ou Gettext | o gerador do tipo certo; exceção com ADR citado no `@moduledoc` |
| `struct/resource-has-access-test` | Resource que nenhum teste cita pelo nome completo (embutidos e o token do AshAuthentication ficam de fora) | `mix hidra.gen.resource`, ou o teste no caminho espelhado |
| `struct/domain-wired` | Domain fora do `:ash_domains` ou das `exports` do Boundary | `mix hidra.gen.domain` |

O código que o próprio Hidra gera passa nessas regras (verificado nos cenários do `hidra.new`):
o `Seeds` dos papéis cita o ADR dele, e o accounts gera o teste de acesso dos perfis.

## Formato da mensagem

Toda regra emite as quatro partes:

```
[ash/no-ash-in-web] lib/meu_app_web/live/admin/access_live.ex:753
LiveViews não chamam Ash direto.
Por quê: policies, tenant e actor ficam no domain; chamada direta pula a code interface.
Como corrigir: defina `define :list_roles, action: :list_for_management` em MeuApp.Accounts
e chame `Accounts.list_roles(actor: actor)`.
Ver: mix hidra.explain ash/no-ash-in-web
```

O "Ver" aponta para um comando local, não para uma URL: o agente lê a explicação sem acesso
à internet. Com `--format json`, as quatro partes viram as chaves `message`, `why`, `fix` e `doc`
([06](06-uso-por-ia.md#formato-json-do-hidracheck)).

A parte "Como corrigir" diz qual é o código certo, não só o que é proibido. É ela que faz o
agente resolver a causa em vez de contornar a regra.

## `mix hidra.check`

Roda a partir da raiz do monorepo ou de `api/` (o resultado é o mesmo), nesta ordem, e para no primeiro erro:

1. `mix format --check-formatted`
2. `mix compile --warnings-as-errors` (inclui verifiers e Boundary)
3. `mix credo --strict`
4. `mix ash.codegen --check`
5. `mix hidra.openapi --check`
6. `mix test`
7. Se o monorepo tiver `web/`: `bun run lint`, `bun run check`, `bun run api:gen --check`, `bun run test`, rodados dentro de `web/`

O `mix precommit` dos projetos passa a ser um alias para `mix hidra.check`.

Estado em 2026-11-26 (fase 2, `Hidra.Check`):

- etapas 1 a 6 implementadas; `web` aparece como `skipped` até a fase 5. A etapa `openapi`
  (2026-11-27) roda só quando algum arquivo de `lib/` tem `use AshJsonApi.Router` no começo de
  uma linha; sem router, fica `skipped`;
- o projeto é tratado como projeto Ash quando algum app tem `:ash_domains` em `config/config.exs`;
  só então rodam `codegen` e a exigência do Boundary (`check/boundary-config`);
- na etapa `compile`, aviso de verifier com `[regra]` no texto vira achado daquela regra, e aviso
  do Boundary vira `boundary/forbidden-reference`, ambos com arquivo e linha;
- roda de `api/` (ou de qualquer projeto Mix). Rodar da raiz do monorepo depende do archive
  `hidra_new`, da fase 4;
- cada etapa que falha vira achados com regra própria (`check/format`, `check/compile`,
  `check/credo`, `check/credo-config`, `check/boundary-config`, `check/codegen`, `check/test`, `check/web`,
  `api/contract-versioned`, `check/openapi-config`), todas com
  texto no `hidra.explain`;
- `docs/no-silent-disable` roda antes do Credo, lendo os comentários pelo parser do Elixir,
  porque um `# credo:disable-for-this-file` esconderia o achado dentro do próprio Credo;
- sem o plugin `Hidra.Credo` no `.credo.exs`, a etapa falha com `check/credo-config` em vez
  de passar sem verificar nada.

## Como uma regra nova entra

1. Uma correção acontece (revisão, bug, agente fora do padrão).
2. Pergunta: o desenho pode tornar isso impossível? Se sim, muda o desenho e para aqui.
3. Senão, escolhe o mecanismo pela tabela do topo.
4. A regra entra com:
   - testes do caso proibido e do caso permitido;
   - mensagem nas quatro partes;
   - linha neste catálogo com a correção que a originou;
   - texto do `mix hidra.explain` e atualização do `usage-rules.md`.
5. Release do framework; os projetos atualizam com `mix hidra.upgrade`.

Regras só entram por esse caminho. Uma regra sem a correção que a originou é suspeita de ser gosto pessoal.
