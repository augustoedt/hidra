# 03 — Regras da API

A API pública é sempre **AshJsonApi** (JSON:API). Controllers próprios só existem para o que
não é recurso: sessão (`/api/session`), webhooks, health check.

## Regras

As regras com mecanismo Verifier ficam na extensão `Hidra.Domain`, ligada em cada domain
([ADR 0013](../decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md)):

```elixir
use Ash.Domain, otp_app: :meu_app, extensions: [AshJsonApi.Domain, Hidra.Domain]
```

| ID | Regra | Mecanismo | Motivo |
|---|---|---|---|
| `api/authorizer-required` | Todo resource com rota JSON:API usa `Ash.Policy.Authorizer` e tem policies (no resource ou no domain). A cobertura de cada action exposta por uma permissão entra na fase 3 | Verifier | Rota sem policy expõe dados sem checagem |
| `api/routes-in-domain` | As rotas ficam no `json_api do routes` do domain, nunca no resource | Verifier | Recomendação do AshJsonApi: o domain é a superfície da API |
| `api/index-paginated` | Rota `index` aponta para uma read action com `pagination`. A opção `paginate?` da rota não conta: o AshJsonApi 1.8 a aceita mas não a guarda | Verifier | Listagem sem paginação devolve a tabela inteira |
| `api/no-aggregates-in-bulk-routes` | Rotas `delete` e `patch` não devolvem aggregates: os campos da resposta (os `default_fields` da rota, senão os do resource, senão os atributos públicos) não incluem aggregate | Verifier | O AshJsonApi roda essas rotas em lote e não carrega aggregates (500 `does not allow subqueries in from`) |
| `api/explicit-public-fields` | Atributo com nome de segredo (senha, hash, token, chave, sufixos `_token`, `_secret`, `_password`) não é `public? true`. `config :hidra, :secret_fields` acrescenta nomes; não há lista de exceções | Verifier | Campo secreto marcado `public? true` aparece na API |
| `api/primary-read-plain` | O read primário não tem preparation (onde a ordenação mora) nem filtro; listagens ordenadas usam uma action própria. Vale mesmo com `primary_read_warning?: false`. Conta também as preparations globais (bloco `preparations`), que se aplicam a toda read, inclusive a primária (guia Preparations); hoje a regra só olha as da action | Verifier | O Ash usa o read primário em relacionamentos e policies |
| `api/no-authorize-false-default` | Nenhum `define` de code interface tem `authorize?: false` em `default_options` | Verifier (`Hidra.Domain`) | O `default_options` se mescla a toda chamada: um `authorize?: false` ali faz a web pular a autorização sem aparecer no código da web (guia Code Interface, seção Default Options). A regra entra na fase 3 |
| `api/provider-errors-as-validation` | Erro de serviço externo vira erro de validação (400 legível), nunca erro desconhecido (500) | Desenho: helper `Hidra.Errors.external/2` usado pelos geradores de integração | Sem isso, a falha do provedor aparece como "Something went wrong" |
| `api/contract-versioned` | `priv/openapi.json` está atualizado | CI ([abaixo](#contrato-versionado)) | Padrão |

## Expor um resource e autenticar o cliente

Decidido por [ADR 0023](../decisions/0023-api-utilizavel-rotas-geradas-e-login-com-token.md).

```bash
mix hidra.gen.resource Blog.Post --attrs title:string:required --api --yes
mix ash.codegen add_posts && mix hidra.openapi
```

- O resource ganha o AshJsonApi (tipo `"post"`), o domain ganha as rotas em
  `base_route "/posts"` (`index`, `get`, `post`, `patch`, `delete`) e entra no roteador; o teste
  gerado cria pelo POST e lista pelo GET, com as permissões do projeto.
- Login: `POST /api/auth/user/password/sign_in` com `{"user": {"email", "password"}}` devolve
  `{"token": ...}`; o cliente manda `Authorization: Bearer <token>`. Senha errada: 401.
- O ator (com o papel) e o tenant da conta chegam ao AshJsonApi pelo `Hidra.Access.Plug`; sem
  token, a requisição não tem ator e as policies negam.

## Sessão e CORS

Fase 5, parte 1 ([ADR 0025](../decisions/0025-modos-de-front-e-base-visual.md)), gerados com
`accounts` e `api` (ou `typescript`):

- `GET /api/session` (`<Web>.SessionController`, pipeline `:api`): com o token, devolve a conta
  (`id`, `email`, `realm`, `status`), o papel (`key`, `name`), as permissões efetivas
  (`Hidra.Access.permissions/1`: quem tem uma reservada tem todas do catálogo; conta suspensa,
  nenhuma), o tenant e a unidade (`Hidra.Account.Session.payload/1`). Sem token ou com token que
  não vale, 401; sem conseguir conferir (banco fora, ao ler o token, a conta ou o papel), 503, e o
  cliente não apaga a credencial. O front usa isso para decidir o que mostrar; quem autoriza é o
  backend.
- `DELETE /api/session`: logout; revoga o token e responde 204. No HTTP, o token deixa de valer
  na requisição seguinte; os sockets abertos com ele fecham na hora (`SocketSession.sign_out/2`), e
  um socket que escape do fechamento é recusado no comando seguinte (`SocketSession.revalidate/1`).
- CORS: `Hidra.Plug.Cors` no endpoint, antes do router, com `config :hidra, cors_origins: [...]`
  (vazio por padrão: nenhuma origem de fora liberada). Origem declarada recebe ela mesma em
  `access-control-allow-origin`, nunca `*`, e o preflight termina com 204. É o que o modo `public`
  do front (app estático, Capacitor) precisa.

## Contrato versionado

1. `mix hidra.openapi` gera `api/priv/openapi.json` a partir do `AshJsonApi.OpenApi`, sem precisar do servidor rodando.
2. O arquivo é commitado.
3. `mix hidra.check` regenera o arquivo e falha se o `git diff` mostrar diferença.
4. O front lê esse arquivo pelo caminho relativo no monorepo (`../api/priv/openapi.json`, em `web/hidra.config.ts`), não pela URL do servidor,
   e regenera o SDK com `bun run api:gen`. O check do front também falha se o SDK estiver desatualizado.

Estado (2026-11-27): `mix hidra.openapi` usa o `spec/0` do router (`use AshJsonApi.Router`),
com o título, a versão e o `modify_open_api` dele, e grava o JSON com as chaves em ordem, para o
diff mostrar só o que mudou. `--check` compara com o arquivo em vez do `git diff`: o efeito é o
mesmo com o arquivo commitado, e funciona fora de um repositório git. Precisa de
`open_api_spex`; sem router ou sem a dependência, o erro é `check/openapi-config`. O passo 4
(front) entra na fase 5.

Como back e front estão no mesmo repositório, a mudança de contrato, o SDK regenerado e o ajuste
nas páginas entram no mesmo commit. Um PR que muda a API sem ajustar o front não passa no check.

## Convenções

- Nome de rota em kebab-case no plural, igual ao `type` do JSON:API.
- Filtros e ordenação expostos por allowlist na action (`derive_filter?`/`derive_sort?` desligados por padrão no `Hidra.Resource`).
- Erros traduzidos pelo domínio gettext `errors` (pt_BR), com `mix ash.gen.gettext` no fluxo de upgrade.
- Autenticação da API por bearer token do AshAuthentication (`/api/auth`, [acima](#expor-um-resource-e-autenticar-o-cliente)). No front web, quem guarda e envia o token é o BFF, nunca o browser; app estático com token no aparelho é ADR da fase 5.
