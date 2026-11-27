defmodule Hidra.ResourceTest do
  use ExUnit.Case, async: true

  alias Hidra.Fixtures.Base.Note

  test "liga o authorizer e o bloco permissions" do
    assert Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(Note)
    assert Hidra.Dsl.Permissions in Spark.extensions(Note)
  end

  test "não duplica a extensão passada também pelo resource" do
    assert Enum.count(Spark.extensions(Note), &(&1 == Hidra.Dsl.Permissions)) == 1
  end

  test "as policies do bloco permissions rodam" do
    actor = %{id: "a", role: %{permissions: [:users_read]}}
    assert {:ok, []} = Ash.read(Note, actor: actor)
    assert {:ok, []} = Ash.read(Note, actor: %{id: "b", role: %{permissions: []}})

    assert Enum.any?(
             Ash.Policy.Info.policies(Note),
             &(&1.description == "hidra: permissão users_read")
           )
  end
end
