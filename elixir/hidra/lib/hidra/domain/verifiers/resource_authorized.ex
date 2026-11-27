defmodule Hidra.Domain.Verifiers.ResourceAuthorized do
  @moduledoc """
  Regra `rbac/resource-authorized`: todo resource do domain usa `Ash.Policy.Authorizer`.

  Resource sem authorizer aceita qualquer chamada (guia Actors & Authorization: "If a resource has
  no authorizers, then all requests will be allowed"). Com o authorizer e sem policy aplicável, o
  Ash nega; então nenhum resource fica aberto por esquecimento. Embedded resources ficam de fora:
  são lidos e escritos pelo resource que os contém.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    dsl
    |> Verifier.resources()
    |> Enum.reject(&(Info.embedded?(&1) or authorized?(&1)))
    |> Enum.map(fn resource ->
      Verifier.error(
        "rbac/resource-authorized",
        dsl,
        "#{inspect(resource)} não usa Ash.Policy.Authorizer",
        [:resources]
      )
    end)
    |> Verifier.result()
  end

  defp authorized?(resource), do: Ash.Policy.Authorizer in Info.authorizers(resource)
end
