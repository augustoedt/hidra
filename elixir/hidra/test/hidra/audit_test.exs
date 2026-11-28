defmodule Hidra.AuditTest do
  @moduledoc """
  A configuração que o `hidra.gen.audit` escreve, com o RBAC do Hidra: cada mudança deixa versão
  com o ator, o segredo sai redigido e o histórico segue a permissão de leitura do registro.
  """
  use ExUnit.Case, async: false

  alias Hidra.Fixtures.Admin.Note
  alias Hidra.Fixtures.Rbac.User

  @system Hidra.Access.system_actor()

  defp actor(permissions) do
    user =
      Ash.Seed.seed!(User, %{
        email: "a#{System.unique_integer([:positive])}@x.com",
        realm: :backoffice
      })

    Map.put(user, :role, %{permissions: permissions})
  end

  defp versions(note, actor),
    do:
      note |> Ash.load!(:paper_trail_versions, actor: actor) |> Map.fetch!(:paper_trail_versions)

  test "criar e editar deixam versões com o ator, o nome da action e o segredo redigido" do
    actor = actor([:users_manage])

    note =
      Note
      |> Ash.Changeset.for_create(:create, %{body: "a", secret: "s3"}, actor: actor)
      |> Ash.create!()

    note |> Ash.Changeset.for_update(:update, %{body: "b"}, actor: actor) |> Ash.update!()

    versions = Enum.sort_by(versions(note, @system), & &1.version_inserted_at, DateTime)

    assert Enum.map(versions, & &1.version_action_name) == [:create, :update]
    assert Enum.all?(versions, &(&1.user_id == actor.id))
    # No ETS as chaves são átomos; no Postgres, texto (o mapa passa por JSON).
    assert [create, update] =
             Enum.map(versions, &Map.new(&1.changes, fn {k, v} -> {to_string(k), v} end))

    assert create["body"] == "a"
    assert create["secret"] == "REDACTED"
    # O AshPaperTrail inclui o atributo sensível redigido mesmo quando ele não mudou.
    assert update == %{"body" => "b", "secret" => "REDACTED"}
  end

  test "o histórico segue a leitura do registro: sem users_read, vazio" do
    actor = actor([:users_manage])

    note =
      Note
      |> Ash.Changeset.for_create(:create, %{body: "c"}, actor: actor)
      |> Ash.create!()

    assert [_] = versions(note, actor([:users_read]))
    assert [] = versions(note, actor([]))
  end
end
