defmodule Hidra.Account.Session do
  @moduledoc """
  O que `GET /api/session` devolve sobre a conta logada (ADR 0025): o front, nos modos `bff` e
  `public`, decide o que mostrar com isso. Quem autoriza continua sendo o backend.

      %{
        user: %{id: ..., email: "ana@x.com", realm: "backoffice", status: "active"},
        role: %{key: "owner", name: "Dono"} | nil,
        permissions: ["users_read", ...],
        tenant: "..." | nil,
        unit: "..." | nil
      }

  As permissões são as efetivas do rbac (`Hidra.Access.permissions/1`, com o papel carregado pelo
  `Hidra.Access.Plug`); sem o rbac, a lista é vazia. Tenant e unidade vêm da conta (módulo tenant).
  """

  @compile {:no_warn_undefined, [Hidra.Access]}

  @doc "A sessão da conta, pronta para JSON."
  @spec payload(struct()) :: map()
  def payload(user) do
    %{
      user: %{
        id: user.id,
        email: to_string(user.email),
        realm: to_string(Map.get(user, :realm)),
        status: to_string(Map.get(user, :status))
      },
      role: role(Map.get(user, :role)),
      permissions: Enum.map(permissions(user), &to_string/1),
      tenant: Map.get(user, :tenant_id),
      unit: Map.get(user, :unit_id)
    }
  end

  defp role(%{key: key} = role), do: %{key: to_string(key), name: Map.get(role, :name)}
  defp role(_role), do: nil

  defp permissions(user) do
    if Code.ensure_loaded?(Hidra.Access), do: Hidra.Access.permissions(user), else: []
  end
end
