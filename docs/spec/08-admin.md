# 08 — Admin

Decidido por [ADR 0008](../decisions/0008-admin-por-templates.md). Referência: a skill `phoenix-ash-admin-ui` (shell `sidebar-07`, conteúdo `dashboard-01`,
tokens semânticos OKLCH).

O `--admin` não escolhe só onde o admin roda: escolhe também **o template de como ele é construído**.
Nos dois modos, o admin sai de templates prontos, com o mesmo shell, os mesmos tipos de página e as
mesmas regras. O agente gera a tela com um comando e edita só o que é do negócio.

## Modos

| `--admin` | Onde roda | Componentes | Formulário |
|---|---|---|---|
| `liveview` (padrão) | `api/lib/meu_app_web/live/admin/`, live session própria | `MeuAppWeb.Admin.Components` (function components no estilo shadcn, só os usados) | `AshPhoenix.Form` sobre as actions do resource |
| `api` | `web/src/routes/(app)/admin/` | shadcn-svelte, adicionado pela CLI com versão fixada | form action do SvelteKit validada pelo schema Zod gerado pelo hey-api |

Nos dois casos o backend é quem autoriza. O admin só esconde o que o ator não pode fazer.

## Estado (2026-11-27)

Pronto no modo `liveview`: o shell, gerado pelo `mix hidra.admin.install` (que o `hidra.install`
chama quando há `ash_authentication_phoenix`), com componentes, menu, painel, a saída
`/admin/sem-acesso`, os tokens em `assets/css/admin.css`, o scope `/admin` no router e o teste
do admin. Decisões de acesso, dependência e nomes em
[ADR 0018](../decisions/0018-admin-liveview-acesso-e-componentes.md).

Pronto também o `mix hidra.gen.admin` no modo `liveview`: lê o resource compilado e gera index
(paginada, com ações por linha e exclusão com confirmação), show e form (`form_to_<define>` do
AshPhoenix, acrescentado ao domain), as rotas na live session `:hidra_admin`, o item do menu e o
teste. Cada página protege a rota pela permissão de leitura (`on_mount` com redirecionamento para
`/admin`) e mostra cada botão pelo `can_<define>?(current_scope, ...)`. Exige a code interface
que o `hidra.gen.resource` gera e a read primária paginada por offset (o `hidra.gen.resource`
passou a gerá-la). Diferenças do desenho acima: `destroy` é uma ação da index, não uma página; a
coluna de id e os atributos `sensitive?` ficam fora da lista; os erros de campo ainda saem em
inglês (gettext entra depois).

Prontas também as telas de papéis (`/admin/roles`, com `roles_manage`: permissões agrupadas por
área, com o nome da área vindo de `Permission.area/1`; papel com permissão reservada fora da
edição; papel do sistema, `built_in?`, fora da exclusão e marcado "do sistema"; papel em uso
recusado com o motivo) e de contas (`/admin/accounts`, com `users_read`: lista por realm com o
status em português, "ativa" ou "suspensa", e, com `can_assign_user_role?`, seletor dos papéis do
realm). O `hidra.admin.install` as acrescenta também
a um admin gerado antes delas.

Auditoria: `mix hidra.gen.audit Dominio.Resource` liga o AshPaperTrail no resource
(`changes_only`, nome da action, timestamps ignorados, `sensitive_attributes :redact`,
`belongs_to_actor :user`, `apply_can_read_policy? true` para o histórico seguir a leitura do
registro, e `reference_source? false` para o histórico sobreviver à exclusão) e no domain
(`include_versions? true`), e gera o teste. O `hidra.gen.admin` de um resource auditado põe o
histórico no detalhe: quando, action, quem (para quem lê contas) e o que mudou. O atributo
sensível aparece como `REDACTED` em toda versão, mesmo sem mudar (comportamento do AshPaperTrail).
Um detalhe gerado antes da auditoria não ganha o histórico sozinho: apague o `show.ex` e rode o
`hidra.gen.admin` de novo.

Ainda não: o `hidra.gen.admin.eject`, as regras `admin/*` e o modo `api` (fase 5).

Nomes na interface (perfil de acesso, aplicação, abas de contas, histórico, rótulos de campo):
[ADR 0019](../decisions/0019-nomes-de-realms-e-termos-do-admin.md).

## O que o template define

### Shell (gerado uma vez pelo `hidra.admin.install`)

- sidebar esquerda recolhível (16rem, recolhida 4rem) com grupos, item ativo com `aria-current="page"`;
- drawer no mobile com backdrop e Escape;
- header com trigger, breadcrumb, título e ações da página;
- rodapé da sidebar com o usuário, o papel e o logout;
- com tenancy ligada, o tenant ativo no header;
- tema com tokens semânticos (`background`, `foreground`, `sidebar-*`, `chart-*`), claro e escuro;
- entrada: `/` leva ao login, o login leva ao dashboard, e uma conta sem acesso ao admin recebe saída explícita, nunca um loop.

O menu é lido de um módulo só (`MeuAppWeb.Admin.Nav` ou `web/src/lib/admin/nav.ts`). Cada item
declara a permissão que o exibe; o gerador acrescenta o item ao criar a tela.

### Páginas (geradas por resource pelo `hidra.gen.admin`)

| Página | Conteúdo | Lê do resource |
|---|---|---|
| `index` | Tabela paginada, busca, filtros, estado vazio (`Empty`), ações por linha | read action paginada, campos públicos, permissões de `create`, `update`, `destroy` |
| `show` | Card com os campos, abas para relacionamentos, histórico do PaperTrail | read por id, relacionamentos públicos, versões |
| `form` | Criar e editar com `Field`, erros por campo, botão com spinner | atributos aceitos pelas actions `create` e `update` |
| `destroy` | Confirmação em `AlertDialog`, mensagem do erro do Ash quando bloqueado | action `destroy` |

As páginas usam a code interface do domain, nunca `Ash.*` direto, e cada botão aparece só se o
helper `can_<define>?(current_scope, registro)` gerado pelo Ash devolve `true` (modo `liveview`); no
modo `api`, o `can()` lê as permissões da sessão. Em qualquer caso, quem autoriza é a policy gerada
pelo bloco `permissions` ([02](02-rbac.md)).

### Telas que já vêm prontas

- dashboard vazio, com o espaço dos cards de métricas;
- papéis: lista, criação, edição de permissões agrupadas por área, exclusão bloqueada quando o
  papel está em uso;
- contas do realm, com atribuição de papel;
- com tenancy: tenants, no admin da plataforma.

## Gerador

```bash
mix hidra.gen.admin Accounts.User --pages index,show,form --yes
```

- Funciona nos dois modos: lê `config :hidra, admin: :liveview | :api` e gera no lugar certo.
- `--pages` tem como padrão `index,show,form`. `--nav "Usuários"` define o rótulo do menu.
- Falha com a mensagem da regra correspondente se o resource não tem bloco `permissions`, não tem
  read paginada ou não está exposto (no modo `api`, sem rota JSON:API).
- Gera também o teste: no modo `liveview`, teste de LiveView com um ator sem permissão (não vê o
  botão, recebe 403 na rota protegida por `require_permission`, e a leitura de um registro pela code
  interface devolve `NotFound`, não `Forbidden`, como o Ash faz para não revelar que o registro
  existe) e outro com permissão; no modo `api`, teste Playwright do mesmo par.
- Idempotente: rodar de novo não sobrescreve uma página já editada. O diff aparece em `--dry-run`.

## Personalizar o template

Os templates ficam no pacote do admin (`elixir/hidra_admin/priv/templates/admin/{liveview,svelte}`). O projeto
pode sobrescrever qualquer um copiando para `api/priv/hidra/templates/admin/...` com
`mix hidra.gen.admin.eject <página>`; o gerador passa a usar a cópia do projeto. A cópia
sobrescrita aparece em `mix hidra.info` para o agente saber que o padrão mudou.

## Regras

| ID | Regra | Mecanismo |
|---|---|---|
| `admin/route-guarded` | Toda rota do admin está numa live session com `{:require_permission, p}` (LiveView) ou num `+layout.server.ts` que chama `requirePermission` (Svelte) | Credo / ESLint |
| `admin/uses-shell` | Toda página do admin renderiza dentro do shell, não monta layout próprio | Credo / ESLint |
| `admin/components-only` | Tabela, formulário, diálogo e badge vêm dos componentes do admin, não de markup solto (`<table>`, `<dialog>`) | Credo / ESLint |
| `admin/nav-has-permission` | Todo item do menu declara permissão | Credo / ESLint |
| `ash/no-ash-in-web` | Vale também aqui: a página chama a code interface | Credo ([05](05-lint-e-check.md)) |

## Fora do escopo

- Admin CRUD genérico em tempo de execução, como o AshAdmin (que continua só em dev). O Hidra
  gera páginas que passam a ser código do projeto.
- Catálogo completo de componentes: o modo `liveview` gera só os componentes usados, sem
  `phia_ui`, Backpex ou daisyUI.
