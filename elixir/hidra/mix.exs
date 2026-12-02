defmodule Hidra.MixProject do
  use Mix.Project

  @version "0.1.0"

  def project do
    [
      app: :hidra,
      version: @version,
      elixir: "~> 1.18",
      start_permanent: Mix.env() == :prod,
      elixirc_paths: elixirc_paths(Mix.env()),
      deps: deps(),
      description: "Regras, geradores e verificação para apps Phoenix + Ash + SvelteKit.",
      package: package()
    ]
  end

  def application do
    [extra_applications: [:logger]]
  end

  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_env), do: ["lib"]

  defp deps do
    [
      {:credo, "~> 1.7", runtime: false},
      {:ash, "~> 3.33"},
      {:ash_json_api, "~> 1.7", optional: true},
      {:ash_typescript, "~> 0.19.3", optional: true},
      {:boundary, "~> 0.12", optional: true, runtime: false},
      {:igniter, "~> 0.8", optional: true},
      {:plug, "~> 1.15", optional: true},
      {:phoenix_live_view, "~> 1.0", optional: true},
      {:ash_authentication, "~> 4.15", optional: true},
      {:simple_sat, "~> 0.1", only: :test},
      {:open_api_spex, "~> 3.16", only: :test},
      {:ash_paper_trail, "~> 0.8", only: :test}
    ]
  end

  defp package do
    [files: ~w(lib priv usage-rules.md usage-rules mix.exs README.md .formatter.exs)]
  end
end
