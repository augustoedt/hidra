# ADR 0024 — Cliente TypeScript: `ash_typescript`, decidido por evidência

- **Data:** 2026-12-01
- **Status:** aceita (2026-12-02)
- **Depende de:** [ADR 0004](0004-front-fala-com-o-backend-so-pelo-servidor.md) (BFF),
  [ADR 0023](0023-api-utilizavel-rotas-geradas-e-login-com-token.md) (login com token)
- **Substitui, se aceita:** a escolha em aberto "hey-api ou `ash_typescript`" da
  [spec 10](../spec/10-modulos.md#cliente-typescript-hey-api-ou-ashtypescript) e da [04](../spec/04-front-sveltekit.md)

## Contexto

A fase 5 precisa de um cliente TypeScript para o front SvelteKit (BFF) e para apps estáticos
(Capacitor) que falam com o Phoenix por token e Channels. As opções eram o hey-api sobre o
`openapi.json` do AshJsonApi e o `ash_typescript`, que gera funções RPC tipadas direto das actions.
A decisão ficou condicionada a um teste prático.

## Evidência (spike de 2026-12-01)

Num projeto do `hidra.new` (accounts, rbac, admin, api, audit), com `ash_typescript` 0.19.3, Postgres
e o login por token do ADR 0023. O código do spike ficou fora do repositório (projeto descartável).

| Ponto | Resultado |
|---|---|
| Instala e gera o TypeScript (funções, tipos, Zod) | sim, pelo `mix igniter.install ash_typescript`; mas as rotas saíram erradas (`post ""` no escopo do navegador) e foram corrigidas à mão |
| Funções geradas fora do navegador (runtime de servidor, como o `load` do SvelteKit), com `Authorization: Bearer` | sim: com `posts_manage` cria e lista; sem a permissão e sem token, recusa (`headers` e `customFetch` por chamada) |
| Mesma coisa como cliente estático | o mecanismo é o mesmo (fetch com token); de outra origem precisa de CORS, como qualquer cliente da API |
| Por Channel (WebSocket), autenticado pelo token | sim: socket com `ash_actor` e `ash_tenant` vindos do token, com o papel carregado; cria, lista, recusa sem permissão; token inválido não conecta |
| Tipos pela seleção de campos | sim: pedido só `title`, acessar `id` é erro de compilação (`tsc --strict`) |

Achados que o Hidra precisa tratar:

1. **Tenant vindo do cliente.** Pelo HTTP, um `tenant` enviado nos parâmetros tem precedência sobre
   o do conn (`AshTypescript.Rpc` documenta isso). Num projeto com tenant, a conta de um cliente
   poderia ler outro. O controller do Hidra tem de descartar o parâmetro e usar só o tenant da
   conta (`tenant/no-tenant-from-params`). Pelo Channel não acontece: vale só o que o socket guarda.
2. **Instalador.** As rotas saem erradas num projeto do Hidra e no pipeline do navegador (sessão e
   CSRF). O Hidra instala do jeito dele: `/rpc/run` e `/rpc/validate` no pipeline `:api` (token).
3. **Tipos do `phoenix`.** O código gerado com Channels precisa de `@types/phoenix` no TypeScript estrito.
4. **Maturidade.** Versão 0.x, com mudanças incompatíveis nas 0.16 e 0.18: versão fixada e um teste
   de integração do Hidra que gera e roda o cliente a cada atualização.

## Decisão

- O cliente TypeScript do Hidra (front SvelteKit e apps estáticos) é o **`ash_typescript`**, num
  módulo próprio, instalado pelo Hidra: rotas no pipeline `:api`, controller que ignora o tenant do
  cliente, socket autenticado pelo token com o papel carregado, Channels ligados, versão fixada.
- A **JSON:API** (`openapi.json`, módulo `api`) continua para consumidores de fora (outros
  sistemas, outras linguagens).
- O BFF ([ADR 0004](0004-front-fala-com-o-backend-so-pelo-servidor.md)) continua possível: as
  funções rodam no servidor com o token. O modo "cliente público" (app estático com token no
  aparelho) entra por ADR próprio na fase 5.
- Regras novas a escrever com o módulo: toda `rpc_action` exposta tem permissão; o controller do RPC
  não passa `tenant` do cliente.
- **Revisão (2026-12-18, v0.1.1):** o socket validava o token só no `connect`, e um socket aberto
  seguia agindo depois de logout, token vencido, suspensão ou troca de papel. Com o `accounts`, o
  `UserSocket` usa `Hidra.Account.SocketSession` (guarda só a identificação da sessão, nunca o
  token; `id/1` por sessão), o `RpcChannel` confere a sessão no `join` e em cada comando e fecha
  com `session_expired`, e o logout fecha os sockets da sessão na hora
  ([plano](../plans/sessao-socket.md)).

## Como verificar

- `cd elixir/hidra_new && mix test --include docker`: o cenário "serviço" (`accounts,api,typescript`)
  repete o spike a cada rodada, e é ele que diz se uma versão nova do `ash_typescript` pode entrar:
  - gera um resource com `--rpc` e o TypeScript (`priv/typescript/`), e o `hidra.check` roda os
    testes gerados: o RPC cria e lista com o ator e recusa sem ator, pelo HTTP e pelo caminho do
    canal (com `--tenant`, o tenant do cliente é ignorado);
  - o teste do socket gerado: token válido conecta com a conta; inválido, ausente e revogado no
    logout são recusados; com o canal aberto, logout, token vencido, conta suspensa e papel trocado
    valem no comando seguinte, novo `join` depois do logout é recusado e o socket não guarda o
    token; o teste de sessão confere que o logout fecha o socket e que token forjado não fecha;
  - `tsc --strict` no TypeScript gerado com `typescript`, `zod`, `phoenix` e `@types/phoenix` em
    versões fixas (precisa do Bun; sem ele, o cenário avisa que pulou).
- O módulo foi validado de ponta a ponta em 2026-12-02 com o mesmo cliente do spike contra o que o
  `hidra.typescript.install` instala: 8 de 8 (HTTP com Bearer e Channel, permissões, token inválido)
  e `tsc --strict` limpo.
