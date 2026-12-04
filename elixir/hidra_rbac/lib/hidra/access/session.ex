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

  @doc """
  Relê a conta gravada (status e papel numa leitura, com o ator de sistema): o usuário guardado no
  socket do LiveView envelhece, e a suspensão precisa valer no próximo evento como a troca de papel.
  `nil` se a conta sumiu ou está suspensa.
  """
  @spec reload_active(term()) :: struct() | nil
  def reload_active(nil), do: nil

  def reload_active(%resource{id: id}) do
    case Ash.get(resource, id, load: [:role], actor: Hidra.Access.system_actor()) do
      {:ok, user} -> if Map.get(user, :status, :active) == :active, do: user
      _ -> nil
    end
  end
end
