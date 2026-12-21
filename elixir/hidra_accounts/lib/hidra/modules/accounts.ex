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
  def credo_checks, do: [Hidra.Credo.Check.ChannelRevalidates]

  @impl true
  def rules do
    [
      %Hidra.Rule{
        id: "accounts/channel-revalidates",
        mechanism: "Credo (Hidra.Credo.Check.ChannelRevalidates)",
        origin:
          "Channel autenticado só no connect seguia executando comandos depois do logout, do " <>
            "vencimento do token, da suspensão da conta e da troca de papel",
        refs: ["ash_authentication/documentation/topics/tokens.md"],
        message: "Comando de Channel sem conferir a sessão do socket.",
        why:
          "O `connect` do socket roda uma vez, e o Channel vive por horas: o ator guardado na " <>
            "conexão envelhece. Sem conferir a sessão a cada comando, o socket continua agindo " <>
            "depois do logout, do token vencido, da conta suspensa ou do papel trocado.",
        fix:
          "Comece o `handle_in/3` com `Hidra.Account.SocketSession.revalidate(socket)`: com " <>
            "`{:ok, socket}`, siga com o ator relido; com `{:error, :session_expired}`, encerre o " <>
            "canal com `{:stop, {:shutdown, :session_expired}, {:error, %{reason: " <>
            "\"session_expired\"}}, socket}`; com `{:error, :session_unavailable}`, recuse o " <>
            "comando e mantenha o canal.",
        bad: """
        def handle_in("criar", params, socket) do
          {:reply, MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.ash_actor), socket}
        end
        """,
        good: """
        def handle_in("criar", params, socket) do
          case SocketSession.revalidate(socket) do
            {:ok, socket} ->
              {:reply, MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.ash_actor), socket}

            {:error, :session_unavailable} ->
              {:reply, {:error, %{reason: "session_unavailable"}}, socket}

            {:error, :session_expired} ->
              {:stop, {:shutdown, :session_expired}, {:error, %{reason: "session_expired"}}, socket}
          end
        end
        """
      },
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
