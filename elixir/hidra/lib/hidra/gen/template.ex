defmodule Hidra.Gen.Template do
  @moduledoc """
  Templates dos geradores (`priv/templates/` do pacote dono: `hidra`, `hidra_admin`...). O projeto pode sobrescrever um template
  copiando-o para `priv/hidra/templates/` com o mesmo caminho: o gerador passa a usar a cópia.
  """

  @doc """
  Renderiza o template (`\"admin/liveview/nav.ex.eex\"`) com os assigns. `app` é o pacote dono do
  template (`:hidra_admin` para o admin).
  """
  @spec render(String.t(), keyword(), atom()) :: String.t()
  def render(path, assigns, app \\ :hidra),
    do: path |> source(app) |> EEx.eval_file(assigns: assigns)

  @doc "Caminho do template usado: a cópia do projeto, se existir, ou a do pacote dono."
  @spec source(String.t(), atom()) :: String.t()
  def source(path, app \\ :hidra) do
    project = Path.join("priv/hidra/templates", path)

    if File.regular?(project),
      do: project,
      else: Path.join(:code.priv_dir(app), "templates/" <> path)
  end

  @doc "Templates sobrescritos pelo projeto (para o `hidra.info`)."
  @spec overridden() :: [String.t()]
  def overridden do
    "priv/hidra/templates/**/*.eex"
    |> Path.wildcard()
    |> Enum.map(&Path.relative_to(&1, "priv/hidra/templates"))
  end
end
