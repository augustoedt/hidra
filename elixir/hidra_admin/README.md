# hidra_admin

Módulo `admin` do Hidra. Admin LiveView: painel, perfis de acesso, contas e telas por resource, a partir de templates que viram código do projeto ([spec 08](../../docs/spec/08-admin.md)).

- **Depende de:** `hidra_accounts`, `hidra_rbac` e, no projeto, o AshAuthentication.Phoenix.
- **Instala:** `mix hidra.install --with admin --yes` (pacote `hidra`), que chama o instalador do
  módulo. No `mix.exs`: `{:hidra_admin, github: "augustoedt/hidra", sparse: "elixir/hidra_admin", override: true}`.
- **Comandos:** `mix hidra.admin.install`, `mix hidra.gen.admin Dominio.Recurso [--nav Rótulo] [--labels campo:Rótulo]`. Ajuda completa em `mix help <comando>`.
- **Peças:** templates em `priv/templates/admin`.

Testes: `mix test` e `mix test --include integration` (gera projetos reais).
