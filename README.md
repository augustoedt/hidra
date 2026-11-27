# Hidra

Framework para padronizar aplicações fullstack **Phoenix + Ash** com frontend **SvelteKit**.
Uma CLI gera o projeto a partir de templates configuráveis. Um conjunto de regras (lint,
verifiers Spark e checagens de CI) mantém o código dentro do padrão depois da geração.

> **Status:** fases 1 e 2 implementadas: `mix hidra.check`, `mix hidra.explain`, o hook de
> agente, os Credo checks, a extensão `Hidra.Domain` com as regras de API e o Boundary, em
> [`elixir/hidra`](elixir/hidra/README.md). As fases seguintes estão no [roadmap](docs/plans/roadmap.md).

## Por que existe

As skills de scaffold (`scaffold-phoenix-ash`, `scaffold-sveltekit`) descrevem passos que um
agente interpreta a cada execução. As regras que elas trazem não precisam de julgamento,
então viram código: geradores determinísticos e checagens que falham quando o padrão é
violado. Toda correção que um humano faz num agente vira uma regra nova.

## Comece por

1. [Índice da documentação](docs/README.md)
2. [Visão geral da especificação](docs/spec/00-visao-geral.md)
3. [Estado atual e próximo passo](docs/checkpoints/project-state.md)
