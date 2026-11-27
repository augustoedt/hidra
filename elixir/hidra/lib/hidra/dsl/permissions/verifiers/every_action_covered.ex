defmodule Hidra.Dsl.Permissions.Verifiers.EveryActionCovered do
  @moduledoc """
  Regra `rbac/every-action-covered`: toda action do resource aparece em `action` (com permissão)
  ou em `public`, e o bloco não cita action que não existe. Sem isso, uma action nova nasce sem
  policy e o Ash a nega sem explicar por quê.
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier
  alias Hidra.Dsl.Permissions.Info

  @impl true
  def verify(dsl) do
    module = Spark.Dsl.Verifier.get_persisted(dsl, :module)
    actions = dsl |> Ash.Resource.Info.actions() |> Enum.map(& &1.name)
    declared = dsl |> Info.declared_actions() |> Enum.uniq()

    [
      problem(
        dsl,
        actions -- declared,
        "#{inspect(module)} tem action sem permissão nem `public`"
      ),
      problem(
        dsl,
        Enum.uniq(declared -- actions),
        "#{inspect(module)} cita action que não existe"
      )
    ]
    |> Enum.reject(&is_nil/1)
    |> Verifier.result()
  end

  defp problem(_dsl, [], _text), do: nil

  defp problem(dsl, names, text) do
    Verifier.error(
      "rbac/every-action-covered",
      dsl,
      "#{text}: #{Enum.map_join(names, ", ", &inspect/1)}",
      [:permissions]
    )
  end
end
