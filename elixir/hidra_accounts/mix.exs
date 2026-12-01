defmodule HidraAccounts.MixProject do
  use Mix.Project

  # Módulo accounts do Hidra: autenticação, User, realms e perfis (ADR 0021).
  def project do
    [
      app: :hidra_accounts,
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
      {:ash_authentication, "~> 4.15", optional: true},
      {:plug, "~> 1.15", optional: true},
      {:simple_sat, "~> 0.1", only: :test}
    ]
  end
end
