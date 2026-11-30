defmodule Hidra.Dsl.Permissions.Verifiers.KnownPermission do
  @moduledoc """
  Regra `rbac/known-permission`: toda permissão do bloco existe no catálogo configurado em
  `config :hidra, :permission_catalog` (um `Ash.Type.Enum`).
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier
  alias Hidra.Dsl.Permissions.{Action, Info}

  @impl true
  def verify(dsl) do
    case Application.get_env(:hidra, :permission_catalog) do
      nil ->
        {:error,
         Verifier.error(
           "rbac/known-permission",
           dsl,
           "`config :hidra, :permission_catalog` não está configurado",
           [:permissions]
         )}

      catalog ->
        known = catalog.values()

        dsl
        |> Info.permissions()
        |> Enum.filter(&match?(%Action{}, &1))
        |> Enum.reject(&(&1.permission in known))
        |> Enum.map(fn entry ->
          Verifier.error(
            "rbac/known-permission",
            dsl,
            "#{inspect(entry.permission)} não está em #{inspect(catalog)}",
            [:permissions, :action],
            Verifier.anno(entry)
          )
        end)
        |> Verifier.result()
    end
  end
end
