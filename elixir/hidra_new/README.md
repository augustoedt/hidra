# hidra_new

Archive com o `mix hidra.new`: cria um projeto Hidra (monorepo com `api/`) com os módulos
escolhidos.

```bash
mix archive.install git https://github.com/augustoedt/hidra.git sparse elixir/hidra_new
mix hidra.new meu_app                               # accounts, rbac, admin, api, audit
mix hidra.new saas --with accounts,rbac,admin,tenant
mix help hidra.new                                  # todas as opções
```

`--with` escolhe os módulos (`accounts`, `rbac`, `admin`, `api`, `audit`, `tenant`); as
dependências entram sozinhas (`admin` traz `accounts` e `rbac`) e o projeto recebe só os pacotes
deles. Precisa dos archives `igniter_new` e `phx_new` e, para o setup (padrão), do Docker.
Decisões nos ADRs 0020 e 0021 (`docs/decisions/`).

Testes: `mix test` (executor falso) e `mix test --include docker` (projetos reais com Postgres:
completo, serviço e multitenant).
