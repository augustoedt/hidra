# Plano — Front gerado (fase 5)

## Resumo

- **Status:** em andamento desde 2026-12-02; decisões nos ADRs [0024](../decisions/0024-cliente-typescript-ash-typescript-por-evidencia.md)
  (cliente TypeScript) e [0025](../decisions/0025-modos-de-front-e-base-visual.md) (modos e base visual).
- **Objetivo:** o `hidra.new --front svelte` gera `web/` em SvelteKit e TypeScript estrito, nos
  modos `bff` e `public` e com a base visual `shadcn`, `daisyui` ou `tailwind`, já com login,
  sessão, área segura e o cliente TypeScript ligados.
- **Gate:** cada parte termina com o cenário com Docker do `hidra.new` passando, com login de
  verdade pelo front.
- **Proibido sem aprovação:** publicar pacotes no npm; mudar o ADR 0004 além da exceção do 0025.

Detalhes abaixo, só para quem vai executar o plano.

---

## Partes

1. **Backend da sessão e do modo `public`:** `GET /api/session` (conta, realm, permissões,
   tenant) e CORS restrito às origens declaradas.
   Feita (2026-12-02): [03](../spec/03-api.md#sessão-e-cors); validada num projeto real com `curl`
   (sessão com token, 401 sem token, preflight da origem declarada com 204 e nada para as outras).
2. **Gerador do front, modo `bff`:** `sv create` com versão fixada e os templates do Hidra por
   cima (sem pacotes npm próprios por ora): `hooks.server.ts` com o cookie e o RPC por requisição,
   `/login`, `/logout`, grupo `(app)` com guarda e shell, o `ash_typescript` gerando em
   `web/src/lib/server/`. O `hidra.check` roda `svelte-check` e o lint do `web/`.
   Feita (2026-12-02): `mix hidra.gen.web` ([04](../spec/04-front-sveltekit.md)), `DELETE /api/session`
   (logout com revogação) e a etapa `web` do `hidra.check`; validada num projeto real no navegador
   (redireciona sem sessão, erro de senha, painel com permissões, logout revogando o token).
3. **Modo `public`:** `adapter-static`, token no cliente (com o ponto de troca do armazenamento),
   RPC com Bearer do cliente, socket com reconexão e o guarda no cliente.
   Feita (2026-12-03): `mix hidra.gen.web --mode public` ([04](../spec/04-front-sveltekit.md#modo-public));
   validada num projeto real no navegador (guarda, login de outra origem pelo CORS, painel, post
   criado por HTTP e listado pelo canal do socket, logout revogando o token) e no build estático.
4. **Base visual `--ui`:** `shadcn`, `daisyui` (com o arquivo de tema) e `tailwind` para as telas
   geradas.
   Feita (2026-12-04): [04](../spec/04-front-sveltekit.md#base-visual---ui); as seis combinações
   (modo × base) geradas num projeto real passam em `check`, `lint` e `build`, e as telas do
   `daisyui` e do `shadcn` foram conferidas no navegador.
5. **Prova:** cenários com Docker para `bff` e `public`, com login, sessão e, no `public`, uma
   action pelo canal.
   Feita (2026-12-06): o `hidra.new` gera o `web/` (`--front-mode`, `--ui`) e o cenário
   `hidra_new_front_integration_test.exs` roda os dois modos como em produção (bff no servidor do
   adapter-bun, public como build estático em outra origem) com o Playwright: os testes de ponta a
   ponta gerados passam nos dois e, no public, um post criado pelo HTTP aparece na lista que veio
   pelo canal do socket. Antes disso, a revisão do front trouxe as correções de sessão, logout,
   socket e armazenamento, com testes Vitest gerados.

Depois (fora desta primeira entrega): tradução (Paraglide), o admin no modo `api`
(`hidra.gen.admin` gerando Svelte), regras de lint do front (`front/*`) e os pacotes npm próprios,
quando houver código repetido que os justifique.
