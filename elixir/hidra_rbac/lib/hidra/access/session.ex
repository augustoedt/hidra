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
  Como `active_user/1`, mas separa a recusa da falha de leitura: `{:ok, conta}` (ativa, papel
  carregado), `{:error, :refused}` (sem conta ou suspensa) ou `{:error, :unavailable}` (o papel não
  pôde ser lido, como banco fora). O socket usa este contrato para não encerrar uma sessão válida
  por falha de infraestrutura. `load` troca a leitura do papel (testes).
  """
  @spec load_active(term(), (struct() -> {:ok, struct()} | {:error, term()})) ::
          {:ok, struct()} | {:error, :refused | :unavailable}
  def load_active(user, load \\ &Hidra.Access.load_role/1)
  def load_active(nil, _load), do: {:error, :refused}

  def load_active(user, load) do
    case load.(user) do
      {:ok, user} ->
        if Map.get(user, :status, :active) == :active, do: {:ok, user}, else: {:error, :refused}

      {:error, _error} ->
        {:error, :unavailable}
    end
  rescue
    _exception -> {:error, :unavailable}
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
