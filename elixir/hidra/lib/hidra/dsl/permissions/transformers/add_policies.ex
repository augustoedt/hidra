defmodule Hidra.Dsl.Permissions.Transformers.AddPolicies do
  @moduledoc """
  Gera uma policy por linha do bloco `permissions`.

  Roda antes dos transformers do `Ash.Policy.Authorizer`, para as policies geradas entrarem nos
  caches de policy (`AddMissingFieldPolicies`, `CacheFieldPolicies` e o persister
  `CachePolicyExpressions`). O `Ash.Resource.Builder` não tem helper para policies, então elas
  são montadas com `Spark.Dsl.Transformer.build_entity/4` sobre a seção `policies` do authorizer.
  """

  use Spark.Dsl.Transformer

  alias Hidra.Access.Checks.Can
  alias Hidra.Dsl.Permissions.{Action, Info, Internal, Public}
  alias Spark.Dsl.Transformer

  @impl true
  def before?(Ash.Policy.Authorizer.Transformers.AddMissingFieldPolicies), do: true
  def before?(Ash.Policy.Authorizer.Transformers.CacheFieldPolicies), do: true
  def before?(_), do: false

  @impl true
  def transform(dsl_state) do
    # `add_entity` insere no começo da lista. O bypass entra por último para ficar em primeiro:
    # um bypass só dispensa as policies que vêm depois dele.
    entries =
      dsl_state
      |> Info.permissions()
      |> Enum.reject(&match?(%Internal{}, &1))

    Enum.reduce_while(entries ++ [:reserved_bypass], {:ok, dsl_state}, fn entry, {:ok, dsl} ->
      case policy(entry) do
        {:ok, policy} -> {:cont, {:ok, Transformer.add_entity(dsl, [:policies], policy)}}
        {:error, error} -> {:halt, {:error, error}}
      end
    end)
  end

  # Quem tem uma permissão reservada (super usuário ou ator de sistema) passa por todas as
  # policies do resource (ADR 0016).
  defp policy(:reserved_bypass) do
    checks =
      Enum.map(Hidra.Access.reserved_permissions(), fn permission ->
        Transformer.build_entity!(Ash.Policy.Authorizer, [:policies, :bypass], :authorize_if,
          check: {Can, permission: permission}
        )
      end)

    Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :bypass,
      condition: [{Ash.Policy.Check.Static, result: true}],
      policies: checks,
      description: "hidra: permissões reservadas"
    )
  end

  defp policy(%Action{actions: actions, permission: permission}) do
    build(actions, {Can, permission: permission}, "permissão #{permission}",
      error_message: &Can.error_message/2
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
