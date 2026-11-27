# 02 — RBAC

Decidido por [ADR 0003](../decisions/0003-papeis-editaveis-e-catalogo-fixo.md). Extensões do
ecossistema comparadas em [10](10-modulos.md#permissões-por-que-uma-extensão-própria).

## Modelo

| Conceito | Onde vive | Quem cria |
|---|---|---|
| **Permissão** | `MeuApp.Access.Permission`, um `Ash.Type.Enum` fechado (`users_read`, `users_manage`, `roles_manage`…) | Gerador; depois o projeto edita |
| **Papel** | resource `MeuApp.Access.Role` no banco: `key`, `name`, `realm`, `permissions`, `built_in?` | Gerador; os papéis built-in vêm de seed idempotente (upsert pela `key`) |
| **Atribuição** | `belongs_to :role` na conta (um papel por conta) | Extensão (atributo e relacionamento) |
| **Escopo** | atributo da conta (`tenant_id`, `assigned_organization_ids`) e policy própria | Projeto |
| **Realm** | `:internal`, `:client`… Um papel só pode ser atribuído a uma conta do mesmo realm | Flag `--users` |

Com `--tenancy attribute`, o tenant é o escopo principal, e os papéis editáveis passam a ser por
tenant ([07](07-multitenancy.md#rbac-com-tenancy)).

Permissão e escopo são dimensões separadas: "pode ver usuários" e "de quais organizações"
são policies diferentes, combinadas com E pelo Ash.

## Extensão `Hidra.Dsl.Permissions`

Em cada resource (aqui, o próprio `User`):

```elixir
use Hidra.Resource, domain: MeuApp.Accounts

permissions do
  realm :internal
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

**O transformer gera**, para cada linha `action`:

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
| `NoRoleCheck` | uma policy usa `actor_attribute_equals(:role, …)` ou `^actor(:role)` |
| `RealmMatches` | o realm do bloco não existe na configuração do projeto |

O catálogo é configurado uma vez: `config :hidra, permission_catalog: MeuApp.Access.Permission`.
Com isso, o teste de cobertura do catálogo vira um verifier: permissão que ninguém usa gera
aviso, e permissão desconhecida gera erro.

Nas contas, a extensão `Hidra.Dsl.Account` adiciona `role_id`, o relacionamento com `Role`,
a validação de realm e a change de papel padrão na criação.

## Runtime `Hidra.Access`

| Peça | Comportamento |
|---|---|
| `can?(actor, permission)` | Lê o papel já carregado no ator. Nunca consulta o banco. Ator sem papel carregado → `false`. |
| `Checks.Can` | FilterCheck. Em leitura, sem permissão, filtra para zero linhas; em escrita, nega na hora. |
| `load_role/1` | Carrega o papel uma vez por fronteira de autorização. |
| `Hidra.Access.Plug` | Chama `load_role` em toda requisição HTTP (browser e API). |
| `on_mount :load_role` | Carrega no mount e recarrega a cada `handle_event`. A revogação vale no próximo evento. |
| `on_mount {:require_permission, p}` | Protege um live_session pela permissão, nunca pelo tipo de conta. |
| `Validations.NoEscalation` | Ninguém concede, a um papel, uma permissão que não tem. Permissões reservadas não vão para papéis editáveis. |
| `Validations.RoleNotInUse` | Papel atribuído a alguém não pode ser excluído. Conta sem autorização (`authorize?: false`). |
| Auditoria | `Role` e a action de atribuição com AshPaperTrail, ligados pelo `Hidra.Resource`. |

A sessão (`GET /api/session`) devolve `permissions` como lista de átomos. O front decide o que
mostrar com `can()`, e o backend continua sendo quem autoriza ([04](04-front-sveltekit.md)).

## Gerado uma vez pelo `hidra.install`

- `Permission` com `roles_manage` e as permissões reservadas do realm (`internal_owner`).
- `Role` com as actions `list_for_management`, `create` (a chave é gerada por change, não aceita de quem chama),
  `update` (nome e permissões numa action só), `destroy`.
- Seed dos papéis built-in.
- A tela de papéis no modo de admin escolhido ([08](08-admin.md)), protegida por `roles_manage`.
- Testes: cobertura, escalada, revogação no próximo evento, papel em uso não pode ser excluído.

## Erros comuns que o framework impede

| Erro | Como o framework impede |
|---|---|
| Permissão concedida direto ao usuário | Não existe grant por usuário: a atribuição só aceita `role_id` |
| `user.role` e `role_id` decidindo juntos | O tipo de conta só define realm e escopo; `NoRoleCheck` barra checagem de papel |
| `Ash.get(Role)` a cada `can?` | `can?` só lê o ator; `load_role` fica na fronteira |
| Chave do papel gerada no LiveView | A action `create` gera a chave e não aceita `:key` |
| Página protegida por `role == :admin` | `require_permission` é o único on_mount de autorização gerado |
