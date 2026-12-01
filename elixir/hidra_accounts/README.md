# hidra_accounts

Módulo `accounts` do Hidra. Autenticação (AshAuthentication), um `User` único com realms (`backoffice`, `product`) e um perfil por realm ([ADR 0015](../../docs/decisions/0015-usuario-unico-com-perfil-por-realm.md)).

- **Depende de:** só o núcleo.
- **Instala:** `mix hidra.install --with accounts --yes` (pacote `hidra`), que chama o instalador do
  módulo. No `mix.exs`: `{:hidra_accounts, github: "augustoedt/hidra", sparse: "elixir/hidra_accounts", override: true}`.
- **Comandos:** `mix hidra.accounts.install [--realms a,b] [--auth password,google]`. Ajuda completa em `mix help <comando>`.
- **Peças:** `Hidra.Dsl.Account` (bloco `account`), `Hidra.Account.Changes.ManageProfile` e o teste de acesso dos perfis gerado.

Testes: `mix test` e `mix test --include integration` (gera projetos reais).
