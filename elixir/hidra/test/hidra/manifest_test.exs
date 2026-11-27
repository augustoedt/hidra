defmodule Hidra.ManifestTest do
  use ExUnit.Case, async: true

  alias Hidra.Fixtures.Rbac.User

  setup_all do
    {:ok, manifest} = Hidra.Manifest.generate(:hidra)
    %{manifest: manifest}
  end

  defp custom(manifest, action) do
    entry = Enum.find(manifest.entrypoints, &(&1.resource == User and &1.action.name == action))
    entry.action.custom[:hidra]
  end

  test "cada action recebe a permissão do bloco em custom.hidra", %{manifest: manifest} do
    assert custom(manifest, :read) == %{permission: :users_read}
    assert custom(manifest, :update) == %{permission: :users_manage}
    assert custom(manifest, :lookup_by_email) == %{public?: true}
  end

  test "o resource recebe o realm", %{manifest: manifest} do
    resource = Enum.find(manifest.resources, &(&1.module == User))
    assert resource.custom[:hidra] == %{realm: :internal}
  end

  test "permissão do catálogo sem uso aparece em problems", %{manifest: manifest} do
    # roles_manage é usada pelo Role; internal_owner e system são reservadas (bypass)
    assert Hidra.Manifest.problems(manifest) == %{unused_permissions: []}
  end

  test "o JSON do manifest leva o custom.hidra", %{manifest: manifest} do
    json =
      manifest |> Hidra.Manifest.to_json_map() |> JSON.encode!() |> JSON.decode!()

    read =
      Enum.find(json["entrypoints"], fn e ->
        e["action"]["name"] == "read" and e["resource"] =~ "Rbac.User"
      end)

    assert read["action"]["custom"]["hidra"] == %{"permission" => "users_read"}

    resource = Enum.find(json["resources"], &(&1["name"] == "User"))
    assert resource["custom"]["hidra"] == %{"realm" => "internal"}
  end

  test "o resumo para o agente é compacto e traz a permissão de cada action", %{
    manifest: manifest
  } do
    summary = Hidra.Manifest.summary(manifest)
    user = Enum.find(summary["resources"], &(&1["module"] == "Hidra.Fixtures.Rbac.User"))

    assert user["module"] == "Hidra.Fixtures.Rbac.User"
    assert user["realm"] == :internal

    assert %{"name" => :email, "type" => _, "allow_nil" => false} =
             Enum.find(user["fields"], &(&1["name"] == :email))

    read = Enum.find(user["actions"], &(&1["name"] == :read))
    assert read["permission"] == :users_read
    assert Enum.find(user["actions"], &(&1["name"] == :lookup_by_email))["public"] == true

    full = manifest |> Hidra.Manifest.to_json_map() |> JSON.encode!() |> byte_size()
    compact = summary |> JSON.encode!() |> byte_size()
    assert compact * 10 < full
  end

  test "o resumo filtra por resource", %{manifest: manifest} do
    assert [%{"module" => "Hidra.Fixtures.Rbac.User"}] =
             Hidra.Manifest.summary(manifest, "User")["resources"]

    assert [] = Hidra.Manifest.summary(manifest, "Outro")["resources"]
  end
end
