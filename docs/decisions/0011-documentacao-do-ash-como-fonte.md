# ADR 0011 — A documentação do Ash é a fonte de cada decisão do Hidra

- **Data:** 2026-11-26
- **Status:** aceita (especificação)

## Contexto

O Hidra só configura, gera e verifica código Ash ([00](../spec/00-visao-geral.md)). Uma regra,
um gerador ou um template que contradiz a documentação do Ash ensina o agente a errar em todo
projeto gerado. A documentação do Ash é extensa (topics, how-to, DSL de cada extensão) e muda
entre versões; lembrar dela de cabeça não basta, nem para pessoas nem para modelos.

## Decisão

- Toda regra, gerador, template e extensão do Hidra cita a página da documentação do Ash (ou da
  extensão) em que se apoia, na versão fixada pela matriz do Hidra.
- Antes de implementar, quem desenvolve o Hidra lê essas páginas na versão fixada. A consulta é
  local: `deps/<pacote>/documentation/`, `mix usage_rules.search_docs` e os `llms.txt` do hexdocs.
  O caminho está no [mapa da documentação do Ash](../referencias/ash.md).
- Quando o Ash já resolve algo (um gerador, uma extensão, uma opção da DSL), o Hidra usa isso. O
  Hidra só cria código próprio para o que falta, e o ADR da peça diz o que faltava.
- O mesmo vale para o front: a documentação do Svelte, do SvelteKit e do `sv` (em `llms.txt`) é a
  fonte dos templates e add-ons.
- Os projetos gerados recebem as regras do Ash pelo `usage_rules` no `AGENTS.md`, para que o
  agente do produto também consulte a documentação certa.

## Consequências

- Atualizar a versão do Ash na matriz exige reler as páginas citadas pelas peças afetadas.
- Uma peça sem citação não entra no pacote.

## Como verificar

- Cada `Hidra.Rule` tem o campo da página do Ash citada (a partir da fase 2), e um teste confere
  que nenhuma regra fica sem ele.
- Cada gerador cita no `@moduledoc` as páginas do Ash que segue.
