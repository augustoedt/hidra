defmodule Mix.Tasks.Hidra.ExplainTest do
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Hidra.Explain

  setup do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
  end

  test "explica a regra com exemplos" do
    Explain.run(["ash/no-ash-in-web"])
    assert_received {:mix_shell, :info, [text]}
    assert text =~ "# ash/no-ash-in-web"
    assert text =~ "## Errado"
    assert text =~ "## Certo"
  end

  test "json tem doc" do
    out =
      capture_io(fn ->
        Explain.run(["docs/no-silent-disable", "--format", "json"])
      end)

    assert %{
             "id" => "docs/no-silent-disable",
             "doc" => "mix hidra.explain docs/no-silent-disable"
           } = JSON.decode!(out)
  end

  test "id desconhecido sugere e sai com 1" do
    assert catch_exit(Explain.run(["ash/no-ash-web"])) == {:shutdown, 1}
    assert_received {:mix_shell, :error, [message]}
    assert message =~ "ash/no-ash-in-web"
  end
end
