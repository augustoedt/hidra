defmodule Hidra.Dsl.Account.Info do
  @moduledoc """
  Leitura do bloco `account` (aceita o módulo ou o `dsl_state`). Gerado pelo
  `Spark.InfoGenerator`: `account_role_resource!/1`, `account_default_role/1`, `account/1`.
  """

  use Spark.InfoGenerator, extension: Hidra.Dsl.Account, sections: [:account]

  @doc "Realms declarados pelos perfis."
  @spec realms(module() | map()) :: [atom()]
  def realms(resource), do: resource |> account() |> Enum.map(& &1.realm)

  @doc "Nome do relacionamento do perfil de um realm."
  @spec profile_relationship(atom()) :: atom()
  def profile_relationship(realm), do: :"#{realm}_profile"
end
