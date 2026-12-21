# Regras do Hidra

Cada regra tem o texto completo em `mix hidra.explain <regra>`, que é a fonte autoritativa
(o catálogo fica em `Hidra.Rules`). Este arquivo resume o que o agente mais erra.

## `ash/no-ash-in-web`

Arquivos em `lib/<app>_web/` não chamam `Ash`, `Ash.Query`, `Ash.Changeset` nem `Ash.ActionInput`.

- Certo: `MeuApp.Accounts.list_users!(actor: actor)`, com `define :list_users, action: :read`
  no domain.
- Filtro e ordenação vão para argumentos ou preparations da action, não para `Ash.Query` na tela.
- Continua permitido: `AshPhoenix.Form` sobre um form vindo do domain, `Ash.PlugHelpers`, structs
  de erro (`%Ash.Error.Forbidden{}`) e `Ash.Resource.Info`.
- Formulário: `MeuApp.Accounts.form_to_create_user(actor: actor)` (extensão `AshPhoenix` no domain),
  não `AshPhoenix.Form.for_create(MeuApp.Accounts.User, ...)`: o Boundary proíbe a referência ao resource.

## `ash/no-authorize-false-in-web`

A web não passa `authorize?: false`, nem em keyword list nem com `Keyword.put`.

- Certo: passar `actor:` e deixar a policy decidir.
- Operação de sistema de verdade (ex.: recarregar o usuário da sessão): crie uma action no
  domain com policy própria e chame a code interface dela.

## `ash/no-system-actor-in-web`

A web não chama `Hidra.Access.system_actor/0` nem `Hidra.Actor.system/0` (nem por alias): o ator de
sistema passa por todas as policies, como `authorize?: false`. Ele é para seed, jobs e a carga da
sessão (ADR 0016).

- Certo: ler com o ator da requisição e deixar a policy decidir o que cada um vê.
- Push de Channel (snapshot): leia com o ator de quem recebe, nunca com o de sistema.

## `ash/actor-from-session`

Na web, `actor:` não é um mapa ou struct escrito na hora nem vem de `params`/`payload`: o cliente
escolheria quem ele é.

```elixir
# errado
MeuApp.Pedidos.criar_pedido(params, actor: %{id: params["user_id"]})
# certo
MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.ash_actor)
```

É uma heurística: um ator montado antes numa variável de outro nome não é visto.

## `accounts/channel-revalidates`

Com o módulo `accounts`, todo `handle_in/3` de um Channel da web (`use Phoenix.Channel` ou
`use MeuAppWeb, :channel`) chama `Hidra.Account.SocketSession.revalidate/1`, direto ou por uma
função do próprio módulo que a chame. O `connect` roda uma vez; sem conferir a sessão, o comando
roda com o ator da conexão depois de logout, token vencido, conta suspensa ou papel trocado.

- Certo: `case SocketSession.revalidate(socket)`, seguir com o socket devolvido (ator relido);
  com `{:error, :session_expired}`,
  `{:stop, {:shutdown, :session_expired}, {:error, %{reason: "session_expired"}}, socket}`; com
  `{:error, :session_unavailable}`, `{:reply, {:error, %{reason: "session_unavailable"}}, socket}`
  (o canal fica aberto).
- Cada módulo do arquivo é analisado sozinho; funções contam por nome e aridade, e uma função só
  conta como "revalida" se todas as cláusulas revalidam. Pipes e `rescue`/`catch`/`after` da
  definição entram na análise; aliases valem no escopo (módulo e função).
- É uma heurística: confere que a chamada existe, não que vem antes da operação, que o retorno é
  respeitado nem que todos os caminhos passam por ela, e não segue funções de outros módulos. A
  garantia é do código do Channel.

## `docs/no-silent-disable`

Todo `# credo:disable-*` cita um ADR na mesma linha:

```elixir
# credo:disable-for-next-line Credo.Check.Refactor.Nesting ADR-0004
```

Sem ADR, corrija o código.

## Achados `credo/*`

São checks nativos do Credo ligados no `.credo.exs`. O `doc` do achado traz o
`mix credo explain arquivo:linha` com a explicação.

## Regras da API (`api/*`)

Rodam na compilação, pela extensão `Hidra.Domain` de cada domain. O aviso aparece no `mix compile`
e o `hidra.check` o devolve com o arquivo da rota ou do resource.

- `api/routes-in-domain`: rotas em `json_api do routes do base_route ... end end` do domain.
- `api/index-paginated`: a read da rota `index` declara `pagination offset?: true, keyset?: true, default_limit: 25`.
- `api/no-aggregates-in-bulk-routes`: `patch` e `delete` declaram `default_fields` sem aggregates
  quando o resource tem `default_fields` com aggregates.
- `api/authorizer-required`: resource exposto usa `Ash.Policy.Authorizer` e tem policies.
- `api/primary-read-plain`: read primário sem `prepare` nem `filter`; ordenação numa read própria.
- `api/explicit-public-fields`: senha, hash, token e segredo nunca `public? true`.

## `boundary/forbidden-reference`

A web (`MeuAppWeb`) depende só do módulo raiz do app, que exporta os domains. Chame a code
interface; não use `%MeuApp.Accounts.User{}` nem `MeuApp.Repo` na web.

## Permissões (módulo `rbac`, `rbac/*`)

O resource declara a permissão de cada action; o Hidra gera as policies.

```elixir
permissions do
  realm :backoffice
  action :read, :users_read
  action [:create, :update, :destroy], :users_manage
  public [:sign_in_with_password]
end
```

- Action nova: acrescente ao bloco na mesma mudança (`rbac/every-action-covered`).
- Resource novo com rbac: passe `--label` em português no `hidra.gen.resource`
  (`--label convites`), para as permissões e a área na tela de perfis não saírem em inglês.
- Permissão nova: `mix hidra.gen.permission` antes de usar (`rbac/known-permission`).
- O próprio usuário (trocar a senha, editar o próprio perfil): `own [:action]` no `User`, ou
  `own [:read, :update], via: :user` num resource da conta. Com permissão e `own` na mesma action,
  vale um ou outro.
- Policy escrita à mão é só para escopo (de quais registros). Nunca `actor_attribute_equals(:role, ...)`
  nem `^actor(:role)` (`rbac/no-role-check`).
- Na web, para esconder um botão: o helper gerado pelo Ash para o `define`,
  `MeuApp.Accounts.can_update_user?(current_scope, user)`. Ele roda as policies de verdade; quem
  autoriza continua sendo a policy.

## Código novo e estrutura (`struct/*`)

- Domain, resource, action e permissão nascem dos geradores (`mix hidra.gen --list --format json`),
  não à mão. Vários de uma vez: um plano JSON e `mix hidra.plan apply plano.json --yes`; depois,
  escreva só o que a lista `todo` da saída pede.
- Nada de schema Ecto, `Repo`/`Ecto.Query` no negócio nem módulo "service" solto (`struct/*`):
  dado é resource, regra é action, change ou validation. Módulo comum só com ADR no `@moduledoc`.
- Resource sem teste é acusado (`struct/resource-has-access-test`): o gerador já cria o teste de
  acesso no caminho espelhado (`test/<app>/<dominio>/<recurso>_test.exs`).
- Auditoria de um resource (módulo `audit`): `mix hidra.gen.audit Dominio.Resource --yes`.

## Contrato da API (módulo `api`)

- Expor um resource na API: `mix hidra.gen.resource Dominio.Recurso ... --api --yes` (rotas no
  domain e teste), depois `mix ash.codegen` e `mix hidra.openapi`. O cliente entra por
  `POST /api/auth/user/password/sign_in` e manda `Authorization: Bearer <token>`; nunca escreva
  controller de login próprio.
- Mudou a API (rota, atributo público, action exposta): rode `mix hidra.openapi` e commite o
  `priv/openapi.json` junto (`api/contract-versioned`).

## Admin (módulo `admin`)

- Tela do admin para um resource: `mix hidra.gen.admin Dominio.Resource --nav Convites --yes`
  depois de compilar (não no mesmo `hidra.plan` que cria o resource); sem `--nav`, o menu mostra o
  nome do módulo em inglês.
- Na interface do admin: `Role` é "Perfil de acesso", `realm` é "Aplicação" (Backoffice, Produto),
  e o campo ganha rótulo com `--labels campo:Rótulo` (ADR 0019).
- Admin LiveView: páginas com `alias MeuAppWeb.Admin.Components, as: UI` (`<UI.button>`), dentro
  do `<UI.admin_shell>`, e o item no `MeuAppWeb.Admin.Nav` com a permissão. Permissão só da web
  (rota, menu) vai em `config :hidra, web_permissions`.
- Auditoria e admin juntos: rode o `hidra.gen.audit` antes do `hidra.gen.admin`, para o detalhe
  sair com o histórico.

## Cliente TypeScript (módulo `typescript`)

- Expor um resource ao front ou app TypeScript: `mix hidra.gen.resource Dominio.Recurso ... --rpc --yes`,
  depois `mix ash_typescript.codegen` (escreve `priv/typescript/`). As funções têm o nome das
  actions (`listPosts`, `createPost`) e mandam o token em `headers`.
- Controller ou canal de RPC chama `Hidra.Rpc.run/3` e `Hidra.Rpc.validate/3`, nunca o
  `AshTypescript.Rpc` direto (`typescript/use-hidra-rpc`): o Hidra descarta o tenant mandado pelo cliente.

## Tenant (módulo `tenant`, `tenant/*`)

- Com o módulo tenant: todo resource novo é `--tenant` (dado de cliente) ou `--global "ADR-0003:
  motivo"` (dado da plataforma, com ADR em `docs/decisions/`). O tenant vem do scope, nunca de
  parâmetro (`tenant/*`, ADR 0022). Partes do tenant que não se veem (filiais): `--tenant --unit`,
  depois de `mix hidra.tenant.install --units`.
- Na web, chame a code interface com `scope: current_scope`; nunca `tenant:` nem `set_tenant`
  (`tenant/no-tenant-from-params`).
- Identity única entre tenants (`all_tenants?: true`), action com `multitenancy :bypass` e generic
  action em resource de tenant pedem ADR ou policy própria; `mix hidra.explain tenant/<regra>`.

## Contas (`Hidra.Dsl.Account`)

Um `User` para autenticar e um perfil por realm com os campos próprios (ADR 0015).

- Criar conta: a action de criação recebe `realm` e `profile` (mapa) e usa
  `change Hidra.Account.Changes.ManageProfile`; o perfil do realm é criado junto.
- Ler o perfil: `load: [:profile]` devolve `%Ash.Union{type: realm, value: perfil}`.
- Trocar papel: só pela action `assign_role` (`role_id`). Ela recusa papel de outro realm e papel
  com permissão que quem atribui não tem.
- Suspender: `status: :suspended`. A conta perde todo acesso; não crie policy própria para isso.
- Seed, jobs e carga do papel: `actor: Hidra.Access.system_actor()`, nunca `authorize?: false`.
- Actions de login do AshAuthentication ficam em `internal [...]` no bloco `permissions`: sem policy
  gerada, só passam pelo bypass do login ou pelo ator de sistema. Não as marque `public`.
- Na web: `scope: conn.assigns.current_scope` (plug `Hidra.Access.Plug`) e, no LiveView,
  `on_mount: [{Hidra.Access.LiveAuth, {:load_role, MeuApp.Scope}}, {Hidra.Access.LiveAuth, {:require_permission, :users_read}}]`.
