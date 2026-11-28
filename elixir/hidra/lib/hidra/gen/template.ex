defmodule Hidra.Gen.Template do
  @moduledoc """
  Templates dos geradores (`priv/templates/` do Hidra). O projeto pode sobrescrever um template
  copiando-o para `priv/hidra/templates/` com o mesmo caminho: o gerador passa a usar a cópia.
  """

  @doc "Renderiza o template (`\"admin/liveview/nav.ex.eex\"`) com os assigns."
  @spec render(String.t(), keyword()) :: String.t()
  def render(path, assigns), do: path |> source() |> EEx.eval_file(assigns: assigns)

  @doc "Caminho do template usado: a cópia do projeto, se existir, ou o do Hidra."
  @spec source(String.t()) :: String.t()
  def source(path) do
    project = Path.join("priv/hidra/templates", path)

    if File.regular?(project),
      do: project,
      else: Path.join(:code.priv_dir(:hidra), "templates/" <> path)
  end

  @doc "Templates sobrescritos pelo projeto (para o `hidra.info`)."
  @spec overridden() :: [String.t()]
  def overridden do
    "priv/hidra/templates/**/*.eex"
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, "priv/hidra/templates"))
  end
end
