defmodule Hidra.Access.Checks.Can do
  @moduledoc """
  Check de policy das permissões do Hidra: `{Hidra.Access.Checks.Can, permission: :users_read}`.

  É uma `Ash.Policy.SimpleCheck`: com o `access_type :filter` padrão, uma leitura sem a
  permissão devolve lista vazia e uma escrita é negada (seção Access Type de
  `ash/documentation/topics/security/policies.md`).
  """

  use Ash.Policy.SimpleCheck

  @impl true
  def describe(opts), do: "ator tem a permissão #{inspect(opts[:permission])}"

  @impl true
  def match?(actor, _context, opts), do: Hidra.Access.can?(actor, opts[:permission])
end
