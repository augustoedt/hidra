defmodule Hidra.Dsl.Permissions.Verifiers.RealmMatches do
  @moduledoc """
  Regra `rbac/realm-matches`: o `realm` do bloco está em `config :hidra, :realms`.
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier
  alias Hidra.Dsl.Permissions.Info

  @impl true
  def verify(dsl) do
    realms = Application.get_env(:hidra, :realms)
    realm = Info.permissions_realm!(dsl)

    cond do
      realms == nil ->
        error(dsl, "`config :hidra, :realms` não está configurado")

      realm not in realms ->
        error(dsl, "o realm #{inspect(realm)} não está em #{inspect(realms)}")

      true ->
        :ok
    end
  end

  defp error(dsl, detail),
    do: {:error, Verifier.error("rbac/realm-matches", dsl, detail, [:permissions, :realm])}
end
