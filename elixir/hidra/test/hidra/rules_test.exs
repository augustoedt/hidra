defmodule Hidra.RulesTest do
  use ExUnit.Case, async: true

  test "ids são únicos e todas as regras têm as quatro partes" do
    rules = Hidra.Rules.all()
    assert rules |> Enum.map(& &1.id) |> Enum.uniq() |> length() == length(rules)

    for rule <- rules do
      assert rule.id =~ ~r/^[a-z]+\/[a-z0-9-]+$/

      for key <- [:message, :why, :fix, :mechanism, :origin],
          do: assert(Map.fetch!(rule, key) != "")
    end
  end

  test "todo check do plugin tem regra no catálogo com exemplos" do
    for check <- Hidra.Credo.checks() do
      [_, id] = Regex.run(~r/mix hidra\.explain ([^`]+)`/, check.explanations()[:check])
      rule = Hidra.Rules.fetch!(id)
      assert rule.bad && rule.good
    end
  end

  test "toda regra fora de check/ e docs/ cita a documentação, e a página existe (ADR 0011)" do
    deps = Mix.Project.deps_path()

    for rule <- Hidra.Rules.all(), not String.starts_with?(rule.id, ["check/", "docs/"]) do
      assert rule.refs != [], "#{rule.id} sem refs"

      for ref <- rule.refs do
        [package | _] = Path.split(ref)

        if File.dir?(Path.join(deps, package)) do
          assert File.exists?(Path.join(deps, ref)), "#{rule.id}: #{ref} não existe em deps/"
        end
      end
    end
  end

  test "similar sugere ids próximos" do
    assert "ash/no-ash-in-web" in Hidra.Rules.similar("ash/no-ash-web")
  end
end
