# ADR 0023 — API utilizável: rotas geradas e login com token

- **Data:** 2026-12-01
- **Status:** aceita
- **Depende de:** [ADR 0013](0013-regras-de-api-em-extensao-de-domain-e-boundary.md) (regras de API),
  [ADR 0021](0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md) (módulos)

## Contexto

Um projeto com o módulo `api` (`mix hidra.new servico --with accounts,api`) nascia com o
`/api/json` montado e o contrato `openapi.json` vazio: nenhum gerador expunha um resource, e não
havia login para um cliente fora do navegador (app, front separado, outro sistema). Num projeto
com rbac, o pipeline `:api` passava ao AshJsonApi a conta sem o papel carregado (o
`set_actor` do AshAuthentication.Phoenix vinha antes do `Hidra.Access.Plug`), e as permissões
negariam tudo pela API.

## Decisão

- **Rotas geradas:** `mix hidra.gen.resource ... --api` (módulo `api`) liga o AshJsonApi no
  resource, no domain e no roteador pelo instalador do próprio AshJsonApi
  (`mix ash.extend <Resource> json_api`), escreve as rotas `index`, `get`, `post`, `patch` e
  `delete` no domain (`api/routes-in-domain`) e o teste que cria pelo POST e lista pelo GET. O
  contrato é atualizado com `mix hidra.openapi`.
- **Login com token:** com `accounts` e `api` (e a estratégia de senha), o
  `hidra.accounts.install` gera `<Web>.ApiAuth` (`use AshAuthentication.Plug`, guia Get Started do
  AshAuthentication), montado em `/api/auth`: `POST /api/auth/user/password/sign_in` devolve
  `{"token": ...}` em JSON, e 401 com credenciais erradas. O pipeline `:api` lê o
  `Authorization: Bearer` pelo `Hidra.Account.Plug.Bearer` (ou pelo `load_from_bearer` do
  AshAuthentication.Phoenix, quando ele já está), sem depender do Phoenix do AshAuthentication.
- **Ator da API:** o `Hidra.Access.Plug` (rbac) põe no conn, além do `current_scope`, o ator do
  Ash (a conta com o papel, `nil` se suspensa) e o tenant da conta (`Ash.PlugHelpers`), que é o
  que o AshJsonApi lê.
- O mesmo token autentica, depois, o WebSocket dos Channels e o "cliente público" da fase 5.

## Consequências

- O BFF da fase 5 ([ADR 0004](0004-front-fala-com-o-backend-so-pelo-servidor.md)) continua: o
  servidor do SvelteKit guarda o token. App estático (Capacitor) que guarda o token no aparelho
  será um ADR próprio na fase 5.
- Cadastro pela API (`register`) existe no `ApiAuth`, mas num projeto com tenant a conta de realm
  de tenant precisa do tenant, que o login público não informa; fica para quando houver o caso.

## Como verificar

- `cd elixir/hidra_new && mix test --include docker`: o cenário "serviço" gera um resource com
  `--api`, o contrato passa a ter `/posts` e o `hidra.check` roda os testes gerados (login pela
  API e as rotas) no Postgres.
