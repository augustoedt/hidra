import Config

# Só os testes do pacote definem resources (test/support). O Ash 3.38 exige a escolha da
# contagem de tamanho de string; o `hidra.new` gera a mesma linha nos projetos.
if config_env() == :test do
  config :ash, default_string_length_count: :codepoints

  # Leitura sem permissão vira filtro (lista vazia), não Forbidden. O `hidra.install` gera a
  # mesma linha (ash/documentation/topics/development/backwards-compatibility-config.md).
  config :ash, policies: [no_filter_static_forbidden_reads?: false]
end

if config_env() == :test do
  config :hidra,
    permission_catalog: Hidra.Fixtures.Rbac.Permission,
    realms: [:backoffice, :product]

  # Domain do fixture de RBAC, lido pelo Ash.Info.Manifest nos testes do Hidra.Manifest.
  config :hidra, ash_domains: [Hidra.Fixtures.Rbac]
end
