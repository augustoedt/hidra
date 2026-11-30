import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints
  config :ash, policies: [no_filter_static_forbidden_reads?: false]

  config :hidra,
    permission_catalog: Hidra.Fixtures.Rbac.Permission,
    realms: [:backoffice, :product]
end
