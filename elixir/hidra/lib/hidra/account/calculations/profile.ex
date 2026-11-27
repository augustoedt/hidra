defmodule Hidra.Account.Calculations.Profile do
  @moduledoc """
  Cálculo `profile` do usuário: devolve o perfil do realm da conta como `%Ash.Union{}`
  (guia "Define Polymorphic Relationships").

  As dependências de um cálculo não passam por autorização (guia Policies). O perfil lido por
  aqui não passa pelas policies do perfil; restrição de campo do perfil fica no `User` ou num field
  policy (ADR 0015).
  """

  use Ash.Resource.Calculation

  alias Hidra.Dsl.Account.Info

  @impl true
  def load(_query, opts, _context),
    do: [:realm | Enum.map(opts[:realms], &Info.profile_relationship/1)]

  @impl true
  def strict_loads?, do: false

  @impl true
  def calculate(records, _opts, _context) do
    Enum.map(records, fn record ->
      case Map.get(record, Info.profile_relationship(record.realm)) do
        %Ash.NotLoaded{} -> nil
        nil -> nil
        profile -> %Ash.Union{type: record.realm, value: profile}
      end
    end)
  end
end
