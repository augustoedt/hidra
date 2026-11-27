# ADR 0005 — O agente de IA é usuário principal do framework

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

## Contexto

A maior parte do código dos projetos é escrita por agentes de IA. As skills atuais dependem de o
agente interpretar passos, responder prompts interativos e lembrar das regras. Quando ele erra,
o erro só aparece em revisão ou em produção.

## Decisão

Toda interface do Hidra é desenhada para ser usada por um agente sem ajuda humana:

- comandos sem prompt, com `--yes` e `--dry-run`, e geradores idempotentes;
- saída em JSON com o mesmo formato para back e front, e mensagem com "Como corrigir";
- documentação das regras disponível offline (`mix hidra.explain`), distribuída via `usage_rules`;
- estado do projeto consultável (`mix hidra.info`);
- nenhuma forma de desativar uma regra sem registrar uma decisão.

Uma funcionalidade nova só é aceita se o agente consegue usá-la a partir do `usage-rules.md`
e da saída dos comandos, sem ler o código do framework.

## Consequências

- Cada comando novo precisa de saída JSON e de uma linha na tabela "Tarefa → comando".
- O framework ganha um conjunto de tarefas de avaliação por agente, rodado a cada release.
- O humano usa a mesma CLI. A saída em texto é a padrão, e a saída em JSON vem com `--format json`.

## Como verificar

- Teste do pacote: todo comando roda com stdin fechado sem travar.
- Teste do pacote: `hidra.check --format json` produz JSON válido com as chaves de [06](../spec/06-uso-por-ia.md#formato-json-do-hidracheck).
- Resultado das tarefas de avaliação registrado a cada release.
