defmodule Hidra.ModulesTest do
  use ExUnit.Case, async: true

  alias Hidra.Modules

  test "sem config, todos os módulos ficam ligados" do
    assert Modules.resolve(nil) == {:ok, Modules.names()}
  end

  test "as dependências entram sozinhas e o núcleo está sempre ligado" do
    assert Modules.resolve([:admin]) == {:ok, [:core, :accounts, :rbac, :admin]}
    assert Modules.resolve([:accounts, :api]) == {:ok, [:core, :accounts, :api]}
    assert Modules.resolve([]) == {:ok, [:core]}
  end

  test "nome desconhecido é recusado" do
    assert Modules.resolve([:accounts, :blog]) == {:error, [:blog]}
  end

  test "toda regra pertence a um módulo conhecido, e rbac/* é do rbac" do
    for rule <- Hidra.Rules.all(), do: assert(rule.module in Modules.names(), rule.id)

    assert Hidra.Rules.fetch!("rbac/every-action-covered").module == :rbac
    assert Hidra.Rules.fetch!("api/index-paginated").module == :api
    assert Hidra.Rules.fetch!("ash/no-ash-in-web").module == :core
  end

  test "projeto só com accounts e api não recebe regras rbac/*" do
    {:ok, modules} = Modules.resolve([:accounts, :api])
    ids = Enum.map(Hidra.Rules.for_modules(modules), & &1.id)

    refute Enum.any?(ids, &String.starts_with?(&1, "rbac/"))
    assert "api/index-paginated" in ids
    assert "ash/no-ash-in-web" in ids
  end

  @tag :tmp_dir
  test "lê config :hidra, :modules do projeto", %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "config"))

    File.write!(
      Path.join(dir, "config/config.exs"),
      "import Config\nconfig :hidra, modules: [:audit]\n"
    )

    assert Modules.enabled(dir) == [:core, :audit]

    File.write!(Path.join(dir, "config/config.exs"), "import Config\n")
    assert Modules.enabled(dir) == Modules.names()
  end
end
