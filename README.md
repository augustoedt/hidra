# Hidra

Framework para padronizar aplicações fullstack **Phoenix + Ash** com frontend **SvelteKit**.
Uma CLI gera o projeto a partir de templates configuráveis. Um conjunto de regras (lint,
verifiers Spark e checagens de CI) mantém o código dentro do padrão depois da geração.

> **Status:** fases 1 a 4 implementadas (backend): `mix hidra.new` (archive em
> [`elixir/hidra_new`](elixir/hidra_new)), contas e perfis de acesso com RBAC, admin LiveView,
> geradores, auditoria, Boundary e `mix hidra.check`, em [`elixir/hidra`](elixir/hidra/README.md).
> O front SvelteKit é a fase 5 ([roadmap](docs/plans/roadmap.md)).

```bash
mix archive.install git https://github.com/augustoedt/hidra.git sparse elixir/hidra_new
mix hidra.new meu_app                          # monorepo com api/ e todos os módulos
mix hidra.new servico --with accounts,api      # só API e autenticação
```

## Por que existe

As skills de scaffold (`scaffold-phoenix-ash`, `scaffold-sveltekit`) descrevem passos que um
agente interpreta a cada execução. As regras que elas trazem não precisam de julgamento,
então viram código: geradores determinísticos e checagens que falham quando o padrão é
violado. Toda correção que um humano faz num agente vira uma regra nova.

## Comece por

1. [Índice da documentação](docs/README.md)
2. [Visão geral da especificação](docs/spec/00-visao-geral.md)
3. [Estado atual e próximo passo](docs/checkpoints/project-state.md)
