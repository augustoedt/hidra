# hidra_new

Archive com o `mix hidra.new`: cria um projeto Hidra (monorepo com `api/`).

```bash
mix archive.install git https://github.com/augustoedt/hidra.git sparse elixir/hidra_new
mix hidra.new meu_app
mix help hidra.new
```

Precisa dos archives `igniter_new` e `phx_new` e, para o setup (padrão), do Docker. Decisões em
`docs/decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md`.

Testes: `mix test` (executor falso) e `mix test --include docker` (projeto real com Postgres).
