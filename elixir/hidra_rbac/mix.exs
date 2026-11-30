defmodule HidraRbac.MixProject do
  use Mix.Project

  # Módulo rbac do Hidra: perfis de acesso, catálogo de permissões e policies (ADR 0021).
  def project do
    [
      app: :hidra_rbac,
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
      {:hidra_accounts, path: "../hidra_accounts"},
      {:ash, "~> 3.33"},
      {:igniter, "~> 0.8", optional: true},
      {:plug, "~> 1.15", optional: true},
      {:phoenix_live_view, "~> 1.0", optional: true},
      {:ash_authentication, "~> 4.15", optional: true},
      {:simple_sat, "~> 0.1", only: :test}
    ]
  end
end
