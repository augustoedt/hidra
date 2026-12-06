defmodule Hidra.SkillTest do
  @moduledoc """
  A skill `hidra` (`skills/hidra/` na raiz do repositório) leva cópias das regras de uso do
  pacote, para o agente tê-las antes de o projeto existir. Este teste falha quando a cópia
  envelhece, quando um link da skill aponta para arquivo que não existe ou quando o script de
  preparação deixa de ser bash válido.
  """

  use ExUnit.Case, async: true

  @skill Path.expand("../../../../skills/hidra", __DIR__)
  @package Path.expand("../..", __DIR__)

  test "as referências de regras são cópias exatas das regras de uso do pacote" do
    for {copy, source} <- [
          {"references/usage-rules.md", "usage-rules.md"},
          {"references/usage-rules/regras.md", "usage-rules/regras.md"}
        ] do
      assert File.read!(Path.join(@skill, copy)) == File.read!(Path.join(@package, source)),
             "#{copy} envelheceu: copie de elixir/hidra/#{source}"
    end
  end

  test "todo link relativo da skill aponta para um arquivo que existe" do
    for file <- Path.wildcard(Path.join(@skill, "**/*.md")),
        [_, target] <- Regex.scan(~r/\]\(([^)#:]+\.md)(?:#[^)]*)?\)/, File.read!(file)) do
      assert File.exists?(Path.join(Path.dirname(file), target)),
             "#{Path.relative_to(file, @skill)} aponta para #{target}, que não existe"
    end
  end

  test "o SKILL.md tem nome e descrição no cabeçalho" do
    content = File.read!(Path.join(@skill, "SKILL.md"))
    assert content =~ ~r/\A---\nname: hidra\ndescription: .+\n---\n/
  end

  test "o script de preparação é bash válido" do
    assert {_, 0} = System.cmd("bash", ["-n", Path.join(@skill, "scripts/preflight.sh")])
  end
end
