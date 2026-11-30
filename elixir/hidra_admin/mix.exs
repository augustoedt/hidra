defmodule HidraAdmin.MixProject do
  use Mix.Project

  # Módulo admin do Hidra: admin LiveView, telas de perfis de acesso e contas (ADR 0021).
  def project do
    [
      app: :hidra_admin,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: false,
      deps: deps(),
      package: [files: ~w(lib priv mix.exs README.md .formatter.exs)]
    ]
  end

  def application, do: [extra_applications: [:logger]]

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  defp deps do
    [
      {:hidra, path: "../hidra"},
      {:hidra_accounts, path: "../hidra_accounts"},
      {:hidra_rbac, path: "../hidra_rbac"},
      {:ash, "~> 3.33"},
      {:igniter, "~> 0.8", optional: true},
      {:phoenix_live_view, "~> 1.0", optional: true},
      {:ash_authentication, "~> 4.15", optional: true},
      {:simple_sat, "~> 0.1", only: :test},
      {:ash_paper_trail, "~> 0.8", only: :test}
    ]
  end
end
