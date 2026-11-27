defmodule Hidra.Domain.Verifiers.IndexPaginated do
  @moduledoc """
  Regra `api/index-paginated`: toda rota `index` do domain aponta para uma read action com
  `pagination`.

  Segue `ash/documentation/topics/actions/read-actions.md` (seção Pagination) e
  `ash/documentation/topics/advanced/pagination.livemd`. A opção `paginate?` da rota não é
  considerada: o AshJsonApi 1.8 aceita a opção mas não a guarda na rota.
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    dsl
    |> Verifier.domain_routes()
    |> Enum.filter(&(&1.type == :index))
    |> Enum.reject(&paginated?/1)
    |> Enum.map(fn route ->
      Verifier.error(
        "api/index-paginated",
        dsl,
        Verifier.describe_route(route) <> " usa uma read sem pagination",
        [:json_api, :routes, :index, route.action],
        Verifier.anno(route)
      )
    end)
    |> Verifier.result()
  end

  defp paginated?(route) do
    case Verifier.route_action(route) do
      %{type: :read, pagination: pagination} -> pagination not in [nil, false]
      # generic action em index: o AshJsonApi não pagina; tratada como não paginada
      _other -> false
    end
  end
end
