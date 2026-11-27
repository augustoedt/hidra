defmodule Hidra.Domain.Verifiers.AuthorizerRequired do
  @moduledoc """
  Regra `api/authorizer-required`: todo resource com rota JSON:API usa
  `Ash.Policy.Authorizer` e tem policies (no resource ou no domain).

  A cobertura de cada action exposta por uma permissão entra na fase 3, com o bloco
  `permissions`. Documentação: `ash/documentation/topics/security/policies.md` e
  `ash/documentation/topics/security/actors-and-authorization.md`.
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    domain = Spark.Dsl.Verifier.get_persisted(dsl, :module)

    dsl
    |> Verifier.domain_routes()
    |> Enum.uniq_by(& &1.resource)
    |> Enum.flat_map(fn route ->
      case problem(domain, route.resource) do
        nil ->
          []

        problem ->
          [
            Verifier.error(
              "api/authorizer-required",
              dsl,
              "#{inspect(route.resource)} está exposto na API e #{problem}",
              [:json_api, :routes],
              Verifier.anno(route)
            )
          ]
      end
    end)
    |> Verifier.result()
  end

  defp problem(domain, resource) do
    cond do
      Ash.Policy.Authorizer not in Ash.Resource.Info.authorizers(resource) ->
        "não usa Ash.Policy.Authorizer"

      Ash.Policy.Info.policies(domain, resource) == [] ->
        "não tem policies"

      true ->
        nil
    end
  end
end
