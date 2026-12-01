# AGENTS.md

Antes de qualquer tarefa, leia [`docs/README.md`](docs/README.md) e
[`docs/checkpoints/project-state.md`](docs/checkpoints/project-state.md). Consulte a tabela
**Antes de… → leia** do índice.

- Só implemente a fase do [roadmap](docs/plans/roadmap.md) que o usuário aprovou. Não gere código fora dela.
- Antes de implementar, leia as páginas do Ash da área no [mapa](docs/referencias/ash.md), na versão fixada, e cite-as no código ([ADR 0011](docs/decisions/0011-documentacao-do-ash-como-fonte.md)).
- Use o que o Ash e o ecossistema já têm (geradores, extensões, opções da DSL) antes de escrever código próprio ([ADR 0010](docs/decisions/0010-geradores-primeiro.md), [ADR 0012](docs/decisions/0012-modulos-como-extensoes-ash.md)).
- Antes de entregar, em cada pacote mexido (`elixir/hidra`, `elixir/hidra_*`): `mix test --include integration`
  e `mix credo --strict`. Mudança em gerador ou template roda também `mix test --include docker` em `elixir/hidra_new`.
- Toda regra nova entra em `Hidra.Rules` com teste do caso proibido e do permitido ([05](docs/spec/05-lint-e-check.md#como-uma-regra-nova-entra)).
- Toda decisão nova vira um ADR em `docs/decisions/`. ADRs não são apagados.
- Mudança na especificação atualiza o checkpoint no mesmo passo.
