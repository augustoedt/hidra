defmodule Hidra.Modules.Accounts do
  @moduledoc """
  Módulo `accounts` do Hidra (autenticação, User, realms e perfis). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  @impl true
  def name, do: :accounts

  @impl true
  def requires, do: []

  @impl true
  def description, do: "autenticação, User, realms e perfis"

  @impl true
  def rules do
    [
      %Hidra.Rule{
        id: "accounts/active-only-subject",
        mechanism: "Verifier (Hidra.Dsl.Account.Verifiers.ActiveOnlySubject)",
        origin: "Conta suspensa seguia entrando em projeto sem o módulo rbac",
        refs: ["ash_authentication/documentation/topics/policies-on-authentication-resources.md"],
        message: "A action que transforma token ou sessão em usuário não filtra conta ativa.",
        why:
          "O token, a sessão do navegador, o LiveView e o socket passam pelo `get_by_subject`: sem o " <>
            "filtro, uma conta suspensa continua entrando (sem o rbac, nada mais a barra).",
        fix:
          "Acrescente `prepare Hidra.Account.Preparations.ActiveOnly` na action `get_by_subject` " <>
            "do User, depois do `prepare AshAuthentication.Preparations.FilterBySubject`.",
        bad: """
        read :get_by_subject do
          argument :subject, :string, allow_nil?: false
          get? true
          prepare AshAuthentication.Preparations.FilterBySubject
        end
        """,
        good: """
        read :get_by_subject do
          argument :subject, :string, allow_nil?: false
          get? true
          prepare AshAuthentication.Preparations.FilterBySubject
          prepare Hidra.Account.Preparations.ActiveOnly
        end
        """
      }
    ]
  end
end
