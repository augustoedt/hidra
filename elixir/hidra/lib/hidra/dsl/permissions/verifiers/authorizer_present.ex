defmodule Hidra.Dsl.Permissions.Verifiers.AuthorizerPresent do
  @moduledoc """
  Regra `rbac/authorizer-present`: resource com bloco `permissions` usa `Ash.Policy.Authorizer`;
  sem ele as policies geradas não rodam. Documentação: `ash/documentation/topics/security/policies.md`.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    if Ash.Policy.Authorizer in Info.authorizers(dsl) do
      :ok
    else
      module = Spark.Dsl.Verifier.get_persisted(dsl, :module)

      {:error,
       Verifier.error(
         "rbac/authorizer-present",
         dsl,
         "#{inspect(module)} não usa Ash.Policy.Authorizer",
         [
           :permissions
         ]
       )}
    end
  end
end
