defmodule Hidra.Access do
  @moduledoc """
  Runtime do RBAC do Hidra.

  `can?/2` lê o papel **já carregado** no ator e nunca consulta o banco: quem carrega o papel é
  a fronteira (plug e on_mount), uma vez por requisição ou evento (`docs/spec/02-rbac.md`).
  """

  @reserved [:internal_owner, :system]

  @doc """
  Permissões reservadas: o bypass gerado em cada resource do bloco `permissions` autoriza quem
  tem uma delas, e elas nunca vão para papéis editáveis. `:internal_owner` é o super usuário;
  `:system` é só do ator de sistema (ADR 0016).
  """
  @spec reserved_permissions() :: [atom()]
  def reserved_permissions, do: @reserved

  @doc """
  Ator das operações de sistema (seed, carga do papel da sessão, jobs). Nada no projeto usa
  `authorize?: false` (regras `ash/no-authorize-false-in-web` e `api/no-authorize-false-default`):
  essas operações rodam com este ator, que tem a permissão reservada `:system` e não tem `status`.
  """
  @spec system_actor() :: map()
  def system_actor, do: Hidra.Actor.system()

  @doc """
  Permissões da lista que o ator não tem. Quem tem uma permissão reservada não tem nenhuma faltando.
  """
  @spec missing_permissions(term(), [atom()]) :: [atom()]
  def missing_permissions(actor, permissions) do
    if Enum.any?(@reserved, &can?(actor, &1)),
      do: [],
      else: Enum.reject(permissions, &can?(actor, &1))
  end

  @doc """
  Carrega o papel do usuário com o ator de sistema, uma vez por requisição ou evento (plug e
  on_mount). Depois disso, `can?/2` só lê o ator.
  """
  @spec load_role(struct()) :: {:ok, struct()} | {:error, term()}
  def load_role(user), do: Ash.load(user, :role, actor: system_actor())

  @doc """
  Se o ator tem a permissão. O ator precisa ter `role` carregado com `permissions` (lista de
  átomos); sem papel carregado, a resposta é `false`. Conta com `status` diferente de `:active`
  (suspensa) não tem permissão nenhuma, nem reservada: como toda policy gerada pelo Hidra passa
  por aqui, a conta perde todo acesso. O ator de sistema não tem `status`.
  """
  @spec can?(term(), atom()) :: boolean()
  def can?(%{status: status}, _permission) when status != :active, do: false

  # Permissão reservada vale como todas, como o bypass das policies (ADR 0016): sem isso o dono
  # passaria nas policies e seria barrado nos plugs e `on_mount` da web.
  def can?(%{role: %{permissions: permissions}}, permission) when is_list(permissions),
    do: permission in permissions or Enum.any?(@reserved, &(&1 in permissions))

  def can?(_actor, _permission), do: false

  @doc """
  Permissões efetivas do ator, para o front decidir o que mostrar (`GET /api/session`): as do
  papel; quem tem uma permissão reservada tem todas as do catálogo
  (`config :hidra, permission_catalog`). Conta suspensa ou sem papel carregado: nenhuma. Quem
  autoriza continua sendo a policy no backend.
  """
  @spec permissions(term()) :: [atom()]
  def permissions(%{status: status}) when status != :active, do: []

  def permissions(%{role: %{permissions: permissions}}) when is_list(permissions) do
    if Enum.any?(@reserved, &(&1 in permissions)),
      do: catalog() -- @reserved,
      else: permissions
  end

  def permissions(_actor), do: []

  defp catalog do
    case Application.get_env(:hidra, :permission_catalog) do
      nil -> []
      catalog -> catalog.values()
    end
  end
end
