defmodule Hidra.Access do
  @moduledoc """
  Runtime do RBAC do Hidra.

  `can?/2` lê o papel **já carregado** no ator e nunca consulta o banco: quem carrega o papel é
  a fronteira (plug e on_mount), uma vez por requisição ou evento (`docs/spec/02-rbac.md`).
  """

  @doc """
  Se o ator tem a permissão. O ator precisa ter `role` carregado com `permissions` (lista de
  átomos); sem papel carregado, a resposta é `false`.
  """
  @spec can?(term(), atom()) :: boolean()
  def can?(%{role: %{permissions: permissions}}, permission) when is_list(permissions),
    do: permission in permissions

  def can?(_actor, _permission), do: false
end
