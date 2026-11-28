defmodule Hidra.OpenApiTest do
  use ExUnit.Case, async: true

  alias Hidra.Fixtures.Api.Router
  alias Hidra.OpenApi

  test "acha o router do AshJsonApi entre os módulos do app" do
    assert Router in OpenApi.routers(:hidra)
  end

  test "gera JSON estável, com chaves em ordem e as rotas do domain" do
    json = OpenApi.generate(Router)

    assert json == OpenApi.generate(Router)
    assert String.ends_with?(json, "\n")

    decoded = Jason.decode!(json)
    assert decoded["info"] == %{"title" => "Fixtures", "version" => "1.0"}
    assert Map.has_key?(decoded["paths"], "/roles")
    assert OpenApi.operations(json) >= 5

    keys =
      json
      |> Jason.decode!(objects: :ordered_objects)
      |> Map.get(:values)
      |> Enum.map(&elem(&1, 0))

    assert keys == Enum.sort(keys)
  end
end
