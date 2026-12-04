defmodule Hidra.Dsl.Account.Verifiers.ActiveOnlySubject do
  @moduledoc """
  Regra `accounts/active-only-subject`: com o AshAuthentication, a action que transforma o token
  ou a sessão em usuário (`get_by_subject`) filtra conta ativa (`Hidra.Account.Preparations.ActiveOnly`).
  Sem ela, conta suspensa continua entrando quando o projeto não tem o rbac.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Account.Preparations.ActiveOnly
  alias Hidra.Domain.Verifier
  alias Spark.Dsl.Extension

  @impl true
  def verify(dsl) do
    if AshAuthentication in Extension.get_persisted(dsl, :extensions, []),
      do: verify_action(dsl),
      else: :ok
  end

  defp verify_action(dsl) do
    name = Extension.get_opt(dsl, [:authentication], :get_by_subject_action_name, :get_by_subject)

    case Info.action(dsl, name) do
      nil -> :ok
      action -> if active_only?(action), do: :ok, else: error(dsl, name)
    end
  end

  defp active_only?(action),
    do: Enum.any?(action.preparations, &match?(%{preparation: {ActiveOnly, _}}, &1))

  defp error(dsl, name) do
    {:error,
     Verifier.error(
       "accounts/active-only-subject",
       dsl,
       "a action `#{name}` não filtra conta ativa",
       [:actions, name]
     )}
  end
end
