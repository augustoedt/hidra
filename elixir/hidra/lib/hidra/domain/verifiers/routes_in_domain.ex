defmodule Hidra.Domain.Verifiers.RoutesInDomain do
  @moduledoc """
  Regra `api/routes-in-domain`: resources do domain não declaram rotas JSON:API.

  Segue a recomendação de `ash_json_api/documentation/topics/routing.md`: o domain é a
  superfície da API.
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier
  alias Spark.Dsl.Extension

  @impl true
  def verify(dsl) do
    if Verifier.json_api?() do
      dsl
      |> Verifier.resources()
      |> Enum.flat_map(&errors(dsl, &1))
      |> Verifier.result()
    else
      :ok
    end
  end

  defp errors(dsl, resource) do
    case Extension.get_entities(resource, [:json_api, :routes]) do
      [] ->
        []

      [route | _] = routes ->
        [
          Verifier.error(
            "api/routes-in-domain",
            dsl,
            "#{inspect(resource)} declara #{length(routes)} rota(s) no próprio resource",
            [:json_api, :routes],
            Verifier.anno(route)
          )
        ]
    end
  end
end
