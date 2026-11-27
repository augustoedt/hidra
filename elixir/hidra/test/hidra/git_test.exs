defmodule Hidra.GitTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  test "junta diff da base, staged e não rastreados, só arquivos existentes", %{tmp_dir: tmp_dir} do
    File.cd!(tmp_dir, fn ->
      File.mkdir_p!("lib")
      Enum.each(~w(lib/a.ex lib/b.ex lib/c.ex), &File.write!(&1, ""))

      git = fn "git", args ->
        case args do
          ["rev-parse" | _] -> {"true\n", 0}
          ["merge-base" | _] -> {"abc123\n", 0}
          ["diff", "--name-only", "--relative", "abc123"] -> {"lib/a.ex\nlib/removido.ex\n", 0}
          ["diff", "--name-only", "--relative", "--cached"] -> {"lib/a.ex\nlib/b.ex\n", 0}
          ["ls-files" | _] -> {"lib/c.ex\n", 0}
        end
      end

      assert {:ok, ["lib/a.ex", "lib/b.ex", "lib/c.ex"]} = Hidra.Git.changed_files("main", git)
    end)
  end

  test "fora de um repositório git é erro" do
    git = fn "git", _ -> {"fatal: not a git repository", 128} end
    assert {:error, "fatal: not a git repository"} = Hidra.Git.changed_files("main", git)
  end
end
