# ADR 0010 — Geradores primeiro: o modelo escolhe, o gerador escreve

- **Data:** 2026-11-26
- **Status:** aceita (especificação)

## Contexto

A maior parte do código de um sistema Phoenix/Ash + SvelteKit se repete: resource, domain, code
interface, policy, teste de acesso, rota JSON:API, página de admin, página do front, schema do
formulário. Quando um agente escreve esse código à mão, ele gasta tokens com o que já é conhecido
e erra nos detalhes que as regras do Hidra depois precisam pegar.

Gerador determinístico escreve o mesmo código toda vez, sem custo de tokens e já dentro das
regras. Sobra para o modelo o que só ele faz: entender o pedido, escolher quais geradores rodar
com quais argumentos e escrever a lógica de negócio que não é padrão.

## Decisão

- **Tudo o que é padronizável sai de um gerador.** Escrever à mão código que um gerador do Hidra,
  do Ash ou do `sv` produz é erro, e o `hidra.check` passa a acusar quando for detectável.
- **O Hidra compõe os geradores existentes, não os reescreve.** No backend, os geradores são
  tasks Igniter que chamam `ash.gen.*`, `ash.extend` e os instaladores das extensões
  (`Igniter.compose_task/3`) e acrescentam o que é do Hidra. No front, são add-ons do `sv`
  (pacote `@hidra/sv`) sobre os add-ons oficiais.
- **Um comando, os dois lados.** `mix hidra.gen.*` é a entrada única: gera o backend e, quando há
  `web/`, chama o add-on do `sv` correspondente.
- **O modelo trabalha com um catálogo e um plano.** `mix hidra.gen --list --format json` descreve
  cada gerador (argumentos, o que gera, pré-condições). O modelo pode montar um plano com vários
  passos e aplicá-lo de uma vez com `mix hidra.plan apply plano.json`, com `--dry-run` mostrando o
  diff inteiro antes.
- **Todo gerador segue o contrato** de [09](../spec/09-geradores.md): sem prompt, idempotente,
  `--dry-run`, saída JSON, gera o teste junto e deixa o projeto passando no `hidra.check`.

## Consequências

- O custo de um sistema novo cai para o planejamento: um modelo caro escolhe os geradores e um
  modelo barato (ou nenhum) executa o plano.
- Todo padrão novo que aparecer duas vezes em projetos vira candidato a gerador.
- Os geradores dependem das versões fixadas do Ash, do Igniter e do `sv`; cada release do Hidra
  testa todos os geradores contra a matriz de versões.
- A especificação dos geradores passa a ser o centro da fase 4 do [roadmap](../plans/roadmap.md).

## Como verificar

- O teste de cada gerador roda com `--yes` num projeto gerado, roda de novo sem mudar nada e
  termina com `hidra.check` passando.
- `mix hidra.gen --list --format json` lista todo gerador que existe em `lib/mix/tasks/hidra.gen.*`.
