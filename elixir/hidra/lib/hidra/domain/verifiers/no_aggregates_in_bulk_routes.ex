defmodule Hidra.Domain.Verifiers.NoAggregatesInBulkRoutes do
  @moduledoc """
  Regra `api/no-aggregates-in-bulk-routes`: rotas `patch` e `delete` não devolvem aggregates.

  Os campos da resposta são os `default_fields` da rota, senão os do resource, senão os
  atributos públicos (mesma ordem do AshJsonApi em `AshJsonApi.Controllers.Helpers`). A regra
  acusa quando essa lista inclui um aggregate. Documentação:
  `ash_json_api/documentation/dsls/DSL-AshJsonApi.Domain.md` e
  `ash/documentation/topics/resources/aggregates.md`.
  """

  # AshJsonApi é dependência opcional; as chamadas só acontecem quando ele está carregado.
  @compile {:no_warn_undefined, [AshJsonApi.Resource.Info]}

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    dsl
    |> Verifier.domain_routes()
    |> Enum.filter(&(&1.type in [:patch, :delete]))
    |> Enum.flat_map(&errors(dsl, &1))
    |> Verifier.result()
  end

  defp errors(dsl, route) do
    aggregates = route.resource |> Ash.Resource.Info.aggregates() |> MapSet.new(& &1.name)

    case Enum.filter(fields(route), &MapSet.member?(aggregates, &1)) do
      [] ->
        []

      found ->
        [
          Verifier.error(
            "api/no-aggregates-in-bulk-routes",
            dsl,
            Verifier.describe_route(route) <>
              " devolve os aggregates #{Enum.map_join(found, ", ", &inspect/1)}",
            [:json_api, :routes, route.type, route.action],
            Verifier.anno(route)
          )
        ]
    end
  end

  defp fields(route) do
    route.default_fields || AshJsonApi.Resource.Info.default_fields(route.resource) ||
      Enum.map(Ash.Resource.Info.public_attributes(route.resource), & &1.name)
  end
end
