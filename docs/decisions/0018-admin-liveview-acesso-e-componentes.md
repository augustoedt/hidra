# ADR 0018 — Admin LiveView: `admin_access`, saída sem acesso e componentes por alias

- **Data:** 2026-11-27
- **Status:** aceita (implementada no shell do admin, fase 4)

## Contexto

O shell do admin ([08](../spec/08-admin.md)) foi gerado e testado num projeto Phoenix 1.8 com
AshAuthentication.Phoenix. Quatro fatos vieram desse projeto real:

- O login (`/sign-in`), o `LiveUserAuth` e o `ash_authentication_live_session` vêm do
  `ash_authentication_phoenix`; o Hidra não tem como montar o admin sem eles.
- O dono do sistema tem só a permissão reservada `internal_owner`. Ele passa nas policies pelo
  bypass ([ADR 0016](0016-authorize-always-e-ator-de-sistema.md)), mas o `Hidra.Access.can?/2`,
  usado pelos plugs e `on_mount` da web, olhava só a lista de permissões: o dono seria barrado no
  admin.
- O `use MeuAppWeb, :live_view` do Phoenix 1.8 importa os `CoreComponents`, que já têm `button`
  e `table`; importar os componentes do admin dá chamada ambígua e o projeto não compila.
- O `app.css` do Phoenix 1.8 traz o daisyUI, que define `--color-primary` e os `base-*`. Os nomes do
  shadcn para destaque (`primary`) colidiriam com eles.

## Decisão

- **Acesso:** a permissão `admin_access` ("Acessar o admin") abre a live session `:hidra_admin`.
  Quem entrou e não tem a permissão vai para `/admin/sem-acesso`, que mostra a conta e o logout,
  em vez de voltar ao login, o que viraria um loop. O `{:require_permission, p, caminho}` do
  `Hidra.Access.LiveAuth` faz esse redirecionamento.
- **Permissões só da web:** `config :hidra, web_permissions: [:admin_access]` lista as permissões
  checadas só na web (rota e menu). Elas não contam como "sem uso" no `Hidra.Manifest.problems/1` e
  no teste de cobertura gerado.
- **Permissão reservada vale como todas** também no `Hidra.Access.can?/2`, como o bypass das
  policies. Conta suspensa continua sem nenhuma.
- **Dependência:** o admin exige o `ash_authentication_phoenix`. O `hidra.install` chama o
  `hidra.admin.install` quando acha o `LiveUserAuth`; sem ele, deixa um aviso com o comando de
  instalação.
- **Componentes por alias:** as páginas usam `alias MeuAppWeb.Admin.Components, as: UI` e
  `<UI.button>`, sem import.
- **Tokens:** nomes semânticos do shadcn (`background`, `foreground`, `muted`, `border`, `ring`,
  `destructive`, `sidebar-*`, `chart-*`), com a cor de destaque chamada `brand` em vez de `primary`.

## Consequências

- A tela de papéis levou a chave do papel de átomo para texto e a leitura de papéis a valer também
  para `users_read` ([02](../spec/02-rbac.md)).
- Os templates do admin ficam no pacote `hidra_admin` (`priv/templates/admin/liveview`) e o projeto pode
  sobrescrever um deles em `priv/hidra/templates/` (`Hidra.Gen.Template`).
- Depois do login, o AshAuthentication.Phoenix leva para `/`, não para o painel; o projeto ajusta
  o `AuthController` se quiser.
- Uma tela gerada depois (`hidra.gen.admin`) segue o mesmo padrão: alias `UI` e item no
  `MeuAppWeb.Admin.Nav` com a permissão dele.

## Como verificar

- `test/integration/hidra_admin_test.exs`: num projeto Phoenix criado pelo `igniter.new`, o
  `hidra.install` gera o admin e os testes gerados passam. Sem login, `/admin` vai para
  `/sign-in`; sem `admin_access`, para `/admin/sem-acesso`; com ela, mostra o painel.
- `test/hidra/access/plug_test.exs`: o dono (`internal_owner`) passa no `can?/2`, a conta suspensa
  não.
