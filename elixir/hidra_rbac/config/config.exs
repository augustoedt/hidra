import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints
  config :ash, policies: [no_filter_static_forbidden_reads?: false]

  config :hidra,
    permission_catalog: Hidra.Fixtures.Rbac.Permission,
    realms: [:backoffice, :product]

  # Domain do fixture de RBAC, lido pelo Ash.Info.Manifest nos testes do manifest.
  config :hidra, ash_domains: [Hidra.Fixtures.Rbac]
end
