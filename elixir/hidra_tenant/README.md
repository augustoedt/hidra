# hidra_tenant

Módulo tenant do Hidra: multitenancy por atributo (`tenant_id`) e regras `tenant/*` ([ADR 0022](../../docs/decisions/0022-tenant-declarado-em-ash-explicito.md)).

Instalado pelo `mix hidra.install --with tenant` (pacote `hidra`). Testes: `mix test` e `mix test --include integration`.
