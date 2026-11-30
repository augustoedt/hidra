defmodule Hidra.Account.Validations.RoleNotInUse do
  @moduledoc """
  Validação da exclusão de papéis (`docs/spec/02-rbac.md`): papel do sistema (`built_in?`) não é excluído, e papel
  atribuído a alguma conta também não, porque as contas ficariam sem papel.

      destroy :destroy do
        require_atomic? false
        validate {Hidra.Account.Validations.RoleNotInUse, users: MeuApp.Accounts.User}
      end

  Consulta as contas com o ator de sistema, por isso a action não é atômica.
  """

  use Ash.Resource.Validation

  require Ash.Query

  @impl true
  def init(opts) do
    if is_atom(opts[:users]) and not is_nil(opts[:users]),
      do: {:ok, opts},
      else: {:error, "informe `users:` com o resource de contas"}
  end

  @impl true
  def validate(changeset, opts, _context) do
    role = changeset.data

    cond do
      role.built_in? ->
        {:error, field: :key, message: "papel do sistema não pode ser excluído"}

      in_use?(opts[:users], role.id) ->
        {:error, field: :key, message: "papel em uso: troque o papel das contas antes de excluir"}

      true ->
        :ok
    end
  end

  defp in_use?(users, role_id) do
    users
    |> Ash.Query.filter(role_id == ^role_id)
    |> Ash.exists?(actor: Hidra.Access.system_actor())
  end
end
