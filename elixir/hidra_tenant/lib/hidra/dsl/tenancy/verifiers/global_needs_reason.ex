defmodule Hidra.Dsl.Tenancy.Verifiers.GlobalNeedsReason do
  @moduledoc """
  Regra `tenant/global-needs-reason`: `tenancy do global "..." end` cita um ADR e não convive com
  a multitenancy do Ash no mesmo resource.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    reason = Spark.Dsl.Verifier.get_option(dsl, [:tenancy], :global)
    module = Spark.Dsl.Verifier.get_persisted(dsl, :module)

    cond do
      is_nil(reason) ->
        :ok

      not Hidra.Tenancy.adr?(reason) ->
        error(dsl, "#{inspect(module)} é global sem citar um ADR (#{inspect(reason)})")

      Info.multitenancy_strategy(dsl) ->
        error(dsl, "#{inspect(module)} declara global e também tem multitenancy")

      true ->
        :ok
    end
  end

  defp error(dsl, detail),
    do: {:error, Verifier.error("tenant/global-needs-reason", dsl, detail, [:tenancy, :global])}
end
