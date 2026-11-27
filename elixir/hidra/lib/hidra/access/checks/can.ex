defmodule Hidra.Access.Checks.Can do
  @moduledoc """
  Check de policy das permissões do Hidra: `{Hidra.Access.Checks.Can, permission: :users_read}`.

  É uma `Ash.Policy.SimpleCheck`: com o `access_type :filter` padrão, uma leitura sem a
  permissão devolve lista vazia e uma escrita é negada (seção Access Type de
  `ash/documentation/topics/security/policies.md`).
  """

  use Ash.Policy.SimpleCheck

  alias Hidra.Dsl.Permissions.Info

  @impl true
  def describe(opts), do: "ator tem a permissão #{inspect(opts[:permission])}"

  @impl true
  def match?(actor, _context, opts), do: Hidra.Access.can?(actor, opts[:permission])

  @doc """
  Mensagem da negação das policies geradas pelo bloco `permissions` (guia Policies, seção Custom
  error messages): diz se a conta está suspensa ou qual permissão faltou, para o front e o agente
  não procurarem a causa errada.
  """
  @spec error_message(term(), map()) :: String.t()
  def error_message(_subject, %{actor: %{status: status}}) when status != :active,
    do: "conta #{status}: sem acesso"

  def error_message(_subject, %{resource: resource, action: %{name: name}}) do
    case Info.permission_for(resource, name) do
      permission when is_atom(permission) and permission not in [nil, :public, :internal] ->
        "requer a permissão #{permission}"

      _ ->
        "sem permissão para esta action"
    end
  end
end
