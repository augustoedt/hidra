defmodule Hidra.Access.Checks.Active do
  @moduledoc """
  Ator ativo: falso para conta com `status` diferente de `:active`. O ator de sistema e atores sem
  `status` contam como ativos. Usado com `forbid_unless` nas policies com `own`, para a conta
  suspensa não agir sobre os próprios registros (as permissões já passam por `Hidra.Access.can?/2`).
  """

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(_opts), do: "ator ativo"

  @impl true
  def match?(%{status: status}, _context, _opts), do: status == :active
  def match?(nil, _context, _opts), do: false
  def match?(_actor, _context, _opts), do: true
end
