import Config

if config_env() == :test do
  config :ash, default_string_length_count: :codepoints
  config :ash, policies: [no_filter_static_forbidden_reads?: false]
  config :hidra, tenant_resource: Hidra.Fixtures.Tenancy.Tenant
end
