# hidra_tenant

Módulo `tenant` do Hidra. Multitenancy por atributo (`tenant_id`) com a DSL do próprio Ash, unidade opcional dentro do tenant e as regras `tenant/*` ([spec 07](../../docs/spec/07-multitenancy.md), [ADR 0022](../../docs/decisions/0022-tenant-declarado-em-ash-explicito.md)).

- **Depende de:** só o núcleo; com accounts e rbac, põe tenant na conta e nos papéis.
- **Instala:** `mix hidra.install --with tenant --yes` (pacote `hidra`), que chama o instalador do
  módulo. No `mix.exs`: `{:hidra_tenant, github: "augustoedt/hidra", sparse: "elixir/hidra_tenant", override: true}`.
- **Comandos:** `mix hidra.tenant.install [--units] [--tenant-realms product]` e, nos resources, `mix hidra.gen.resource ... --tenant [--unit]` ou `--global "ADR-..."`. Ajuda completa em `mix help <comando>`.
- **Peças:** `Hidra.Dsl.Tenancy`, os checks `Hidra.Tenancy.Checks.ActorTenant` e `ActorUnit` e os checks Credo `tenant/*`.

Testes: `mix test` e `mix test --include integration` (gera projetos reais).
