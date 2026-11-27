defmodule Hidra.Access.Session do
  @moduledoc """
  O que o plug e o `on_mount` fazem com o usuário autenticado: carregar o papel com o ator de
  sistema e descartar conta suspensa (tratada como sem sessão).
  """

  @doc "Usuário ativo com o papel carregado, ou `nil` (sem usuário, suspenso ou papel ilegível)."
  @spec active_user(term()) :: struct() | nil
  def active_user(nil), do: nil

  def active_user(user) do
    with {:ok, user} <- Hidra.Access.load_role(user),
         :active <- Map.get(user, :status, :active) do
      user
    else
      _ -> nil
    end
  end
end
