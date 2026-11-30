defmodule HidraTenant.MixProject do
  use Mix.Project

  # Módulo tenant do Hidra: multitenancy por atributo e regras tenant/* (ADR 0021, ADR 0022).
  def project do
    [
      app: :hidra_tenant,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      package: [files: ~w(lib mix.exs README.md .formatter.exs)]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:hidra, path: "../hidra"},
      {:ash, "~> 3.33"},
      {:igniter, "~> 0.8", optional: true},
      {:simple_sat, "~> 0.1", only: :test},
      # Para testar o tenant junto com contas e RBAC (parte 2 da etapa 5).
      {:hidra_accounts, path: "../hidra_accounts", only: :test},
      {:hidra_rbac, path: "../hidra_rbac", only: :test},
      {:ash_authentication, "~> 4.15", only: :test}
    ]
  end
end
