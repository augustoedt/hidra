defmodule HidraNew.MixProject do
  use Mix.Project

  # Archive (`mix archive.install`): sem dependências, só orquestra comandos `mix`.
  def project do
    [
      app: :hidra_new,
      version: "0.1.0",
      elixir: "~> 1.18",
      start_permanent: false,
      deps: []
    ]
  end

  def application, do: [extra_applications: [:logger, :eex]]
end
