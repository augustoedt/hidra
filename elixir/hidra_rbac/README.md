# hidra_rbac

Módulo `rbac` do Hidra. Perfis de acesso editáveis no banco, catálogo de permissões fixo e o bloco `permissions`, que gera as policies ([spec 02](../../docs/spec/02-rbac.md)).

- **Depende de:** `hidra_accounts`.
- **Instala:** `mix hidra.install --with rbac --yes` (pacote `hidra`), que chama o instalador do
  módulo. No `mix.exs`: `{:hidra_rbac, github: "augustoedt/hidra", sparse: "elixir/hidra_rbac", override: true}`.
- **Comandos:** `mix hidra.rbac.install`, `mix hidra.gen.permission nome "Descrição" [--area Nome]`. Ajuda completa em `mix help <comando>`.
- **Peças:** `Hidra.Resource`, `Hidra.Dsl.Permissions`, `Hidra.Access` (plug, `LiveAuth`, `can?`) e as regras `rbac/*`.

Testes: `mix test` e `mix test --include integration` (gera projetos reais).
