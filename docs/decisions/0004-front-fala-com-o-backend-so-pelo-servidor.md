# ADR 0004 — O front fala com o backend só pelo servidor (BFF)

- **Data:** 2026-11-25
- **Status:** aceita (especificação)

> **Vigente hoje:** para o modo `bff` do front gerado. O modo `public` (app estático com o token no
> cliente e Channels) é a exceção registrada no [ADR 0025](0025-modos-de-front-e-base-visual.md).
> O cliente da API passou a ser o `ash_typescript` ([ADR 0024](0024-cliente-typescript-ash-typescript-por-evidencia.md)), não o hey-api.

## Contexto

Um SPA chamando a API direto do browser precisa guardar o token em JavaScript, expor CORS e
repetir no cliente decisões que o backend já toma. O padrão adotado usa o servidor do
SvelteKit como BFF: o token fica num cookie httpOnly e as páginas carregam dados em `+page.server.ts`.

## Decisão

- O SDK hey-api é gerado em `src/lib/server/api/`. O SvelteKit proíbe importar `$lib/server` em
  código de cliente, então o browser não tem como chamar o backend.
- Um cliente da API é criado por requisição no `hooks.server.ts`, com o token daquela sessão, e
  fica em `locals.api`.
- A sessão é relida do backend a cada requisição.

## Consequências

- O backend não precisa de CORS para o front.
- Toda navegação faz pelo menos uma chamada a `/api/session`. Aceitável pelo ganho: revogação
  imediata e uma fonte de verdade só.
- Interações que precisam de dados no cliente usam form actions ou endpoints `+server.ts` do
  próprio front, que repassam a chamada.

## Como verificar

- Regras `front/sdk-server-only`, `front/no-global-api-client` e `front/no-backend-fetch` em
  [04](../spec/04-front-sveltekit.md#regras-do-front).
- O build do front falha se um componente importar `$lib/server/api`.
