# 02 — RBAC

Decidido por [ADR 0003](../decisions/0003-papeis-editaveis-e-catalogo-fixo.md). Extensões do
ecossistema comparadas em [10](10-modulos.md#permissões-por-que-uma-extensão-própria).

## Modelo

| Conceito | Onde vive | Quem cria |
|---|---|---|
| **Permissão** | `MeuApp.Access.Permission`, um `Ash.Type.Enum` fechado (`users_read`, `users_manage`, `roles_manage`…), com `@areas` e `area/1`: o nome de cada área (prefixo) na tela de perfis | Gerador; depois o projeto edita |
| **Papel** | resource `MeuApp.Access.Role` no banco: `key`, `name`, `realm`, `permissions`, `built_in?` | Gerador; os papéis do sistema (`built_in?`) vêm de seed idempotente (upsert pela `key`) |
| **Atribuição** | `belongs_to :role` na conta (um papel por conta) | Extensão (atributo e relacionamento) |
| **Escopo** | atributo da conta (`tenant_id`, `assigned_organization_ids`) e policy própria | Projeto |
| **Realm** | `:backoffice` (equipe interna, StaffUser), `:product` (usuários do produto, ProductUser)… Um papel só pode ser atribuído a uma conta do mesmo realm. Cada realm tem um perfil próprio | Flag `--realms` ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)) |

Com o módulo tenant, o tenant é o escopo principal, e os papéis dos realms de tenant passam a ser
de cada tenant ([07](07-multitenancy.md#rbac-com-tenancy)).

Permissão e escopo são dimensões separadas: "pode ver usuários" e "de quais organizações"
são policies diferentes, combinadas com E pelo Ash.

## Extensão `Hidra.Dsl.Permissions`

Em cada resource (aqui, o próprio `User`):

```elixir
use Hidra.Resource, domain: MeuApp.Accounts

permissions do
  realm :backoffice
  action :read, :users_read
  action [:create, :update], :users_manage
  public [:sign_in_with_password]     # actions sem permissão, declaradas de forma explícita
end

policies do
  policy action_type(:read) do        # escopo, escrito à mão
    authorize_if expr(organization_id in ^actor(:assigned_organization_ids))
  end
end
```

Além de `action` (permissão), `public` (qualquer um) e `internal` (só por bypass), a categoria
`own` diz que a action vale para o próprio ator: `own [:change_password]` no `User`
(`id == ^actor(:id)`) e `own [:read, :update], via: :user` num perfil
(`relates_to_actor_via(:user)`). Conta suspensa fica de fora também aqui
(`forbid_unless Hidra.Access.Checks.Active`).

O transformer junta as linhas por action: dentro de uma policy as checagens valem com OU (tem a
permissão, ou é o próprio ator), porque policies diferentes valeriam com E. Uma action citada em
`action :update, :users_manage` e em `own [:update]` aceita quem tem a permissão ou o dono.

**O transformer gera**, para cada linha `action` (e `authorize_if always()` para as `public`), com
`error_message` calculado por `Hidra.Access.Checks.Can.error_message/2`: "requer a permissão <p>"
ou "conta suspended: sem acesso", para o front e o agente saberem a causa (guia Policies, seção
Custom error messages):

```elixir
policy action(:read) do
  authorize_if {Hidra.Access.Checks.Can, permission: :users_read}
end
```

**Os verifiers recusam a compilação quando:**

| Verifier | Falha quando |
|---|---|
| `KnownPermission` | a permissão não está no catálogo configurado |
| `EveryActionCovered` | uma action não está em `action` nem em `public` |
| `NoRoleCheck` | uma policy compara um atributo de papel do ator, por `actor_attribute_equals` ou `^actor(...)`. A lista vem de `config :hidra, :role_attributes`, com padrão `[:role, :admin?, :is_admin, :superuser?]` (a fase 3 amplia a regra, que hoje olha só `:role`) |
| `RealmMatches` | o realm do bloco não existe na configuração do projeto |
| `AuthorizerPresent` | o resource tem o bloco mas não usa `Ash.Policy.Authorizer` |

Os ids das regras são `rbac/known-permission`, `rbac/every-action-covered`, `rbac/no-role-check`,
`rbac/realm-matches` e `rbac/authorizer-present` (`mix hidra.explain <id>`).

Estado em 2026-11-27: `Hidra.Dsl.Permissions` (seção, transformer com bypass reservado e
`error_message`, `Info` e os cinco verifiers), `Hidra.Access` (`can?/2`, `system_actor/0`,
`load_role/1`, `missing_permissions/2`), `Checks.Can` e `Hidra.Dsl.Account` implementados e
testados com `User`, `Role` e perfis em ETS (`test/hidra/dsl/`). A action `assign_role` lê o papel
num `before_action` (só ao executar, não a cada montagem do formulário) e é `require_atomic? false`.
`MeuApp.Scope`, o plug e os `on_mount` entram com o instalador (etapa 5). `Hidra.Resource` (etapa 4)
liga o authorizer e o bloco `permissions` em todo resource; a regra `ash/resource-authorized`
(no `Hidra.Domain`) acusa resource do domain sem `Ash.Policy.Authorizer`, porque resource sem
authorizer aceita qualquer chamada. A auditoria com AshPaperTrail entra com o instalador, que
instala a dependência.

O transformer roda antes dos transformers do `Ash.Policy.Authorizer` (`AddMissingFieldPolicies`,
`CacheFieldPolicies`), para que as policies geradas entrem no cache de expressões do persister
`CachePolicyExpressions`. As policies são montadas com `Spark.Dsl.Transformer.build_entity/4`
sobre a seção `policies` do authorizer (o `Ash.Resource.Builder` não tem helper para policies).
Documentação seguida: `ash/documentation/topics/advanced/writing-extensions.md` e
`ash/documentation/topics/security/policies.md`.

O catálogo é configurado uma vez: `config :hidra, permission_catalog: MeuApp.Access.Permission`.
Com isso, o teste de cobertura do catálogo vira um verifier: permissão que ninguém usa gera
aviso, e permissão desconhecida gera erro.

As changes e validations geradas pela extensão (papel padrão, realm, `NoEscalation`) são módulos
com `atomic/3`, para as actions continuarem atômicas e rodarem em lote (seed, importação). Change
anônima nunca é atômica (guia Changes).

No `User`, a extensão `Hidra.Dsl.Account` adiciona `realm`, `role_id`, o relacionamento com `Role`,
a validação de realm e a change de papel padrão na criação. A partir dos perfis declarados
(`account do profile :backoffice, BackofficeProfile end`), gera um `has_one` por perfil, o cálculo
`profile` (`Ash.Type.Union`) e a validação de que o perfil é o do realm da conta ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)).

## Runtime `Hidra.Access`

| Peça | Comportamento |
|---|---|
| `can?(actor, permission)` | Lê o papel já carregado no ator. Nunca consulta o banco. Ator sem papel carregado → `false`. Usado pelo `Checks.Can` e para montar a lista de permissões da sessão. |
| Conta suspensa | O `Hidra.Dsl.Account` acrescenta `status` (`:active` ou `:suspended`). `can?/2` responde `false` para conta não ativa, inclusive para permissões reservadas; como toda policy gerada passa por ele, a conta perde todo acesso. A negação diz `conta suspended: sem acesso` em vez de apontar uma permissão. |
| Botões na web em Elixir | Os helpers que o Ash gera para cada `define`: `MeuApp.Accounts.can_update_user?(current_scope, user)`. Rodam as policies de verdade, inclusive escopo e checagens por registro, e aceitam o scope. A web não decide botão por `can?/2` de permissão solta (guia Code Interface, seção Authorization Functions). |
| `Checks.Can` | `Ash.Policy.SimpleCheck`. Com o `access_type :filter` padrão, uma leitura sem permissão devolve lista vazia e uma escrita é negada (seção Access Type do guia de policies). A lista vazia exige `config :ash, policies: [no_filter_static_forbidden_reads?: false]`; sem ela, o Ash mantém o comportamento antigo e devolve `Forbidden`. O `hidra.install` gera essa linha. |
| `load_role/1` | Carrega o papel uma vez por fronteira de autorização. |
| `MeuApp.Scope` | Struct gerado com `current_user` (papel carregado) e, com tenancy, `current_tenant`; implementa `Ash.Scope.ToOpts`. A web chama as code interfaces com `scope:` ([ADR 0014](../decisions/0014-ash-scope-no-lugar-de-helper-proprio.md)). |
| `Hidra.Access.Plug` | Chama `load_role` em toda requisição HTTP (browser e API) e deixa o scope em `current_scope`. Conta suspensa fica sem usuário. `Hidra.Access.Plug.RequirePermission` devolve 403 com a permissão que faltou, para rotas que não passam por uma action. |
| Ator de sistema | `Hidra.Access.system_actor/0`, com a permissão reservada `:system`. Seed, carga do papel da sessão e jobs rodam com ele, porque nada no projeto usa `authorize?: false`; o `authorize :always` em todo domain foi revisto porque o próprio Ash usa esse flag internamente ([ADR 0016](../decisions/0016-authorize-always-e-ator-de-sistema.md)). |
| `on_mount {:load_role, Scope}` | `Hidra.Access.LiveAuth`: carrega no mount e relê a conta (status e papel, `Session.reload_active/1`) a cada `handle_event`, atualizando `current_scope`. A revogação e a suspensão valem no próximo evento; conta suspensa com a tela aberta interrompe a tela e vai para `/`. |
| Bypass da permissão reservada | Primeira policy de cada resource do bloco `permissions`, gerada pelo transformer, cobrindo as permissões reservadas `internal_owner` e `system` ([ADR 0016](../decisions/0016-authorize-always-e-ator-de-sistema.md)): `bypass {Hidra.Access.Checks.Can, permission: :internal_owner}`. O super usuário é quem tem a permissão reservada, nunca quem tem um papel com certo nome. É a forma que o guia "Authorize Access to Resources" recomenda para super usuários (bypass no domain). |
| `on_mount {:require_permission, p}` | Protege um live_session pela permissão, nunca pelo tipo de conta. |
| `Validations.NoEscalation` | Ninguém concede, a um papel, uma permissão que não tem. Permissões reservadas não vão para papéis editáveis. |
| `Validations.RoleNotInUse` | Papel atribuído a alguém, ou do sistema (`built_in?`), não pode ser excluído. Conta as contas com o ator de sistema (`users:` aponta o resource de contas); a action de exclusão é `require_atomic? false`. |
| Auditoria | `Role` e a action de atribuição com AshPaperTrail, ligados pelo `Hidra.Resource`. |

## Leitura pelo manifest

O que a extensão declara sai do projeto pelo `Ash.Info.Manifest`, não por código próprio que
varre a DSL ([guia de code generation](../referencias/ash.md)). O Hidra gera o manifest com
`include_private_actions?: true` e grava, em `custom.hidra` de cada action, a permissão exigida,
se ela é pública e o realm. Isso alimenta o `mix hidra.info`, os tipos de permissão do front e os
geradores de admin e páginas. As verificações que cruzam resources (permissão do catálogo que
nenhuma action usa) rodam sobre o manifest.

A sessão (`GET /api/session`) devolve `permissions` como lista de átomos. O front decide o que
mostrar com `can()`, e o backend continua sendo quem autoriza ([04](04-front-sveltekit.md)).

## Gerado uma vez pelo `hidra.install`

Implementado em 2026-11-27; desde a modularização, pelo `mix hidra.install --with accounts,rbac`,
que chama o `hidra.accounts.install` e o `hidra.rbac.install` (`--realms backoffice,product
--auth password,google`):

- config: `:hidra` (catálogo e realms), `base_resources: [Hidra.Resource]`, as configs do Ash que o
  RBAC exige, `redact_sensitive_values_in_errors?: true` (senha e token fora das mensagens de erro)
  e o `.credo.exs` com o plugin do Hidra;
- domain `Access` com `Hidra.Domain`: `Permission` (com `users_read`, `users_manage`, `roles_manage`
  e as reservadas `internal_owner` e `system`), `Role` (com `NoEscalation`, `RoleNotInUse` na
  exclusão e identity `[:key, :realm]`; `built_in?` só pela action `seed`, `internal`: o gestor de
  papéis não cria papel do sistema) e `Seeds` (idempotente: `owner` interno e `member` por realm,
  pela action `seed`);
- conta de dono para desenvolvimento (com senha e realm `backoffice`): `Seeds.dev_owner/2` e um bloco
  no `priv/repo/seeds.exs`, só em dev, com `dono@exemplo.test` e uma senha aleatória deste projeto.
  O `hidra.new` e o alias `mix setup` rodam o seed (o `mix ash.setup` sozinho não roda), então dá
  para entrar no admin e no front logo depois; o resultado do `hidra.new` diz onde estão o email e
  a senha;
- `test/<app>/access_test.exs`: cobertura do catálogo, escalada (atribuir papel e conceder
  permissão reservada), revogação no próximo `load_role`, papel em uso e o `dev_owner`. Contas entram por
  `Ash.Seed`, sem `authorize?: false` (guia Test Resources);
- `MeuApp.Scope` (`Ash.Scope.ToOpts`);
- contas pelo instalador do AshAuthentication (só roda se o `User` não existe, porque ele não é
  idempotente); no `User`, `Hidra.Dsl.Account` e `Hidra.Dsl.Permissions`, com as actions de login
  em `internal`: as do fonte e as que o AshAuthentication cria na compilação (`confirm`,
  `log_out_everywhere`, `sign_in_with_remember_me`);
- um perfil por realm (`BackofficeProfile`, `ProductProfile`), com o auto-cadastro sempre no realm
  `product` e o perfil criado vazio;
- com `--auth google`: estratégia, `UserIdentity`, `register_with_google` em `internal`,
  `hashed_password` aceitando nulo e os segredos lidos do ambiente;
- com router Phoenix, o `Hidra.Access.Plug` nas pipelines `:browser` e `:api` (com vários
  routers, só um aviso, sem prompt).

Rodar de novo não muda nada. Ficam para depois: a tela de papéis ([08](08-admin.md), fase 4), a
auditoria com AshPaperTrail (junto com a aba de histórico do admin) e o Boundary do projeto
existente (o `hidra.new` da fase 4 gera; o `hidra.check` pede com `check/boundary-config`).
Contas sem RBAC ([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)):
`mix hidra.install --with accounts` gera o `User` com realm, status e perfis, sem papel. O
`role_resource` do bloco `account` é opcional; sem ele não há `belongs_to :role`, `assign_role` nem
papel padrão. Os perfis usam policies Ash: o dono lê e edita o próprio perfil, e o ator de sistema
passa. `mix hidra.rbac.install` acrescenta o papel e as permissões depois.

A chave do papel (`key`) é texto com `^[a-z][a-z0-9_]*$`, não átomo: papel criado pela tela tem
chave nova, e átomo vindo de entrada do usuário não é coletado pela VM. Ler papéis exige
`users_read` ou `roles_manage` (a tela de contas mostra e atribui papéis); criar, editar e excluir
exigem `roles_manage`.

Na web (plugs e `on_mount`), `Hidra.Access.can?/2` trata uma permissão reservada como todas, como o
bypass das policies ([ADR 0018](../decisions/0018-admin-liveview-acesso-e-componentes.md)).

Actions do próprio usuário usam `own`: o `change_password` e, nos perfis, `own [:read, :update], via: :user`.

## Erros comuns que o framework impede

| Erro | Como o framework impede |
|---|---|
| Permissão concedida direto ao usuário | Não existe grant por usuário: a atribuição só aceita `role_id` |
| `user.role` e `role_id` decidindo juntos | O tipo de conta só define realm e escopo; `NoRoleCheck` barra checagem de papel |
| `Ash.get(Role)` a cada `can?` | `can?` só lê o ator; `load_role` fica na fronteira |
| Chave do papel gerada no LiveView | A action `create` gera a chave e não aceita `:key` |
| Página protegida por `role == :admin` | `require_permission` é o único on_mount de autorização gerado |
