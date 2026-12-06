# ADR 0025 — Modos de front (`bff` e `public`) e base visual (`--ui`)

- **Data:** 2026-12-02
- **Status:** aceita (especificação; implementação no [plano do front](../plans/front.md))
- **Depende de:** [ADR 0004](0004-front-fala-com-o-backend-so-pelo-servidor.md) (BFF),
  [ADR 0023](0023-api-utilizavel-rotas-geradas-e-login-com-token.md) (login com token),
  [ADR 0024](0024-cliente-typescript-ash-typescript-por-evidencia.md) (cliente TypeScript)

## Contexto

O ADR 0004 fixou um só jeito de o front falar com o backend: o servidor do SvelteKit guarda o
token (BFF). Ele não cobre dois casos reais:

- **app estático** (SPA, ou app de celular empacotado pelo Capacitor), que não tem servidor
  SvelteKit em produção;
- **tempo real no cliente** (WebSocket e Channels), que precisa de uma conexão do próprio
  navegador ou aparelho com o Phoenix, autenticada.

O backend para esses casos já existe e está testado: login pela API devolvendo o token (ADR 0023),
RPC e Channels pelo `ash_typescript` com o token, e o socket que valida o token como o HTTP,
inclusive a revogação (ADR 0024).

Também a base visual não é uma só. Um sistema com área administrativa pede uma biblioteca de
componentes; um front com desenho próprio (um canvas, um tema forte) pede só Tailwind ou um
tema próprio.

## Decisão

- O `hidra.new` gera o front com dois modos (`--front-mode`):
  - **`bff`** (padrão, o ADR 0004): o token fica num cookie httpOnly; o servidor do SvelteKit
    chama o RPC com ele, uma conexão por requisição; o navegador nunca vê o token.
  - **`public`**: app estático (`adapter-static`, pronto para o Capacitor); o token fica no
    cliente; o RPC é chamado do cliente com `Authorization: Bearer`, e o socket abre com o token
    (`new Socket("/socket", {params: {token}})`). Exige CORS no backend para a origem do app e um
    armazenamento do token escolhido pelo projeto (no celular, o armazenamento seguro do aparelho).
- Os dois modos usam o mesmo cliente TypeScript (`ash_typescript`), a mesma sessão
  (`GET /api/session`: conta, realm, permissões, tenant) e as mesmas regras: o tenant vem sempre
  da conta, nunca do cliente.
- A base visual é uma opção (`--ui`), sempre sobre Tailwind v4:
  - **`shadcn`**: shadcn-svelte (padrão no `bff`);
  - **`daisyui`**: daisyUI 5 com um tema do projeto num arquivo próprio;
  - **`tailwind`**: só Tailwind.
  Só o tema e as telas geradas (login e o shell da área segura) mudam entre elas. A mistura de
  shadcn-svelte com daisyUI não é suportada por ora: não há integração oficial (o PR do
  shadcn-svelte foi recusado em 2024), e as duas usam os mesmos nomes de variável (`--border`,
  `--color-primary`).

## Consequências

- O ADR 0004 continua valendo para o modo `bff`; o `public` é uma exceção registrada aqui.
- No `public`, quem rouba o token do aparelho age como a conta até o token vencer ou ser revogado
  no logout. Mitigações: token com validade curta, revogação no logout e armazenamento seguro.
- O CORS do backend fica restrito às origens declaradas do app (nunca `*`).

## Implementação (2026-12-06)

- `mix hidra.gen.web --mode bff|public --ui shadcn|daisyui|tailwind` e, no `hidra.new`,
  `--front-mode bff|public|none` e `--ui`. O padrão do `public`, que a decisão deixou em aberto,
  é `tailwind`. Sem `accounts` e `api` (ou `typescript`) o `hidra.new` não gera front.
- O front sai com testes: Vitest (no `hidra.check`) e Playwright em `e2e/` (fora do `hidra.check`,
  que não sobe o backend).

## Como verificar

- `mix test --include docker test/integration/hidra_new_front_integration_test.exs` (em
  `elixir/hidra_new`): o `hidra.new` gera o `bff`, o cenário gera o `public`, os dois rodam como em
  produção e o Playwright faz login de verdade nos dois; no `public`, abre o socket com o token e
  roda uma action pelo canal.
