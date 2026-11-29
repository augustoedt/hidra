# ADR 0020 — `hidra.new` só com `api/` por ora; código gerado ajustado para o Credo estrito

- **Data:** 2026-11-28
- **Status:** aceita (implementada)

## Contexto

O `mix hidra.new` ([01](../spec/01-cli-e-templates.md)) cria o monorepo e roda o `hidra.check`
no fim: o projeto deve nascer passando. Ao gerar um projeto de verdade, três fatos apareceram:

- O Credo estrito acusa código que o Phoenix, o Ash e o AshAuthentication geram (não o Hidra):
  módulos sem `@moduledoc`, aliases (`Ecto.Adapters.SQL.Sandbox`, `Phoenix.HTML.Form`,
  `AshAuthentication.Phoenix.LiveSession`), ordem de aliases e os `# TODO` dos senders de email.
- O `ash_json_api` instala um router, e o `hidra.check` passa a exigir o `priv/openapi.json`.
- O gerador do Phoenix deixa um `api/.git` vazio mesmo com `--no-git`.

## Decisão

- **Código gerado é ajustado, o Credo fica estrito** (escolha do dono do projeto): o
  `mix hidra.tidy` lê os achados do Credo em JSON e corrige os que têm correção mecânica
  (`ModuleDoc`, `TagTODO` em comentário, `AliasUsage`, `AliasOrder`). Achado de outro tipo faz a
  task sair com 1 e o `hidra.new` parar mostrando qual foi. O `.credo.exs` gerado continua sem
  exceções.
- O TODO dos senders vira `# Pendente:` e o checkpoint do projeto gerado lista "configurar o envio
  de email" como primeiro passo.
- O `hidra.new` roda, nesta ordem: raiz do monorepo, `igniter.new api --with phx.new` com as
  dependências do Ash (`--no-git`), porta do banco, dependência `hidra`, `deps.get`,
  `hidra.install`, `ash.codegen initial`, `hidra.tidy`, `hidra.openapi`, `format`, git na raiz
  (apagando um `api/.git` sem commit) e, com setup, `docker compose up`, `ash.setup` e
  `hidra.check`.
- `web/` (SvelteKit) fica para a fase 5; o `--front` e o `--admin api` ainda não existem.
- O Hidra entra no projeto pelo GitHub (`github: "augustoedt/hidra", sparse: "elixir/hidra"`);
  `--hidra-path` usa um checkout local (desenvolvimento e testes).
- `--db-port` muda a porta do Postgres no `docker-compose.yml` e no `config/dev.exs` e
  `config/test.exs`, para conviver com outros Postgres da máquina.

## Consequências

- Uma versão nova do Phoenix ou do AshAuthentication pode gerar um achado que o `hidra.tidy` não
  conhece; o `hidra.new` para e mostra o achado, e a correção entra no `hidra.tidy`.
- O archive `hidra_new` não tem dependências: só orquestra comandos `mix`, `git` e `docker`.

## Como verificar

- `elixir/hidra_new`: `mix test` (passos e arquivos com um executor falso) e
  `mix test --include docker` (projeto real com Postgres, termina passando no `hidra.check` e um
  segundo `hidra.check` também passa).
