defmodule Hidra.Dsl.Permissions.Transformers.AddPolicies do
  @moduledoc """
  Gera uma policy por linha do bloco `permissions`.

  Roda antes dos transformers do `Ash.Policy.Authorizer`, para as policies geradas entrarem nos
  caches de policy (`AddMissingFieldPolicies`, `CacheFieldPolicies` e o persister
  `CachePolicyExpressions`). O `Ash.Resource.Builder` não tem helper para policies, então elas
  são montadas com `Spark.Dsl.Transformer.build_entity/4` sobre a seção `policies` do authorizer.
  """

  use Spark.Dsl.Transformer

  alias Hidra.Dsl.Permissions.{Action, Info, Public}
  alias Spark.Dsl.Transformer

  @impl true
  def before?(Ash.Policy.Authorizer.Transformers.AddMissingFieldPolicies), do: true
  def before?(Ash.Policy.Authorizer.Transformers.CacheFieldPolicies), do: true
  def before?(_), do: false

  @impl true
  def transform(dsl_state) do
    dsl_state
    |> Info.permissions()
    |> Enum.reduce_while({:ok, dsl_state}, fn entry, {:ok, dsl} ->
      case policy(entry) do
        {:ok, policy} -> {:cont, {:ok, Transformer.add_entity(dsl, [:policies], policy)}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  defp policy(%Action{actions: actions, permission: permission}) do
    build(actions, {Hidra.Access.Checks.Can, permission: permission}, "permissão #{permission}",
      error_message: "requer a permissão #{permission}"
    )
  end

  defp policy(%Public{actions: actions}) do
    build(actions, {Ash.Policy.Check.Static, result: true}, "pública")
  end

  # A mensagem de erro só nomeia a permissão que faltou (guia Policies, seção Custom error
  # messages), para o front e o agente saberem o que pedir.
  defp build(actions, check, description, extra \\ []) do
    with {:ok, check} <-
           Transformer.build_entity(Ash.Policy.Authorizer, [:policies, :policy], :authorize_if,
             check: check
           ) do
      Transformer.build_entity(
        Ash.Policy.Authorizer,
        [:policies],
        :policy,
        [condition: [{Ash.Policy.Check.Action, action: actions}]] ++
          [policies: [check], description: "hidra: " <> description] ++ extra
      )
    end
  end
end
