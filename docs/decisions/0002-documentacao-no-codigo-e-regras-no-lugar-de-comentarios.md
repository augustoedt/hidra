# ADR 0002 — Documentação em `@moduledoc`; comentário de "por quê" vira teste ou regra

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

## Contexto

A proposta original, inspirada numa palestra sobre o framework Dune, era banir cerca de 99%
dos comentários: eles envelhecem e dão ao agente uma desculpa para justificar código fora do
padrão. Em Elixir, porém, `@moduledoc` e `@doc` não são comentários: são a documentação da API,
aparecem no ExDoc e no `h/1`, e o agente lê esses textos.

## Decisão

- `@moduledoc` e `@doc` são obrigatórios em `lib/` e são o lugar da documentação.
- Comentário de linha (`#`) que explica um "por quê" verificável vira teste ou regra. Exemplo: a
  explicação de "`pool_size: 10` porque o banco aceita no máximo 20 conexões" vira um teste que
  verifica o valor e traz a explicação na mensagem.
- Comentários de "por quê" que não dá para verificar continuam permitidos.
- Saídas de emergência são proibidas sem referência:
  - `# credo:disable` sem `ADR-NNNN` na mesma linha;
  - `# TODO` sem link para issue.

## Consequências

- Revisões passam a perguntar "isso pode ser um teste?" diante de um comentário explicativo.
- Desativar uma regra fica caro de propósito: exige escrever a decisão.

## Como verificar

Checks `docs/no-silent-disable`, `docs/todo-needs-issue` e `docs/moduledoc-required` em
[05](../spec/05-lint-e-check.md).
