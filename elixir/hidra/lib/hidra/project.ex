defmodule Hidra.Project do
  @moduledoc """
  O que o `hidra.check` precisa saber do projeto sem compilá-lo.
  """

  @doc """
  Se o projeto em `root` define domains Ash, isto é, se algum app tem `:ash_domains` em
  `config/config.exs` (lido com `Config.Reader`, ambiente `dev`). Depender do Ash não basta:
  uma biblioteca pode depender dele sem ter domains.
  """
  @spec ash_domains?(String.t()) :: boolean()
  def ash_domains?(root) do
    path = Path.join(root, "config/config.exs")

    with true <- File.regular?(path),
         {:ok, config} <- read(path) do
      Enum.any?(config, fn {_app, opts} -> Keyword.get(opts, :ash_domains, []) != [] end)
    else
      _ -> false
    end
  end

  @doc "Config de `:hidra` no `config/config.exs` do projeto em `root` (ou `[]`)."
  @spec hidra_config(String.t()) :: keyword()
  def hidra_config(root) do
    path = Path.join(root, "config/config.exs")

    with true <- File.regular?(path),
         {:ok, config} <- read(path) do
      Keyword.get(config, :hidra, [])
    else
      _ -> []
    end
  end

  defp read(path) do
    {:ok, Config.Reader.read!(path, env: :dev, target: :host)}
  rescue
    _ -> :error
  end
end
