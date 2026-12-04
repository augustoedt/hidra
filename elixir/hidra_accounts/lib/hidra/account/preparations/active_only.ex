defmodule Hidra.Account.Preparations.ActiveOnly do
  @moduledoc """
  Conta suspensa não vira usuário. Vai na action `get_by_subject` do AshAuthentication, por onde
  passam o token da API, a sessão do navegador, o `mount` do LiveView e o socket: o token e a
  sessão de uma conta suspensa deixam de valer, com ou sem o módulo rbac (regra
  `accounts/active-only-subject`).

      read :get_by_subject do
        argument :subject, :string, allow_nil?: false
        get? true
        prepare AshAuthentication.Preparations.FilterBySubject
        prepare Hidra.Account.Preparations.ActiveOnly
      end
  """

  use Ash.Resource.Preparation

  require Ash.Query

  @impl true
  def prepare(query, _opts, _context), do: Ash.Query.filter(query, status == :active)
end
