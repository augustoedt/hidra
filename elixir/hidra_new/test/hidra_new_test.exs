defmodule HidraNewTest do
  use ExUnit.Case, async: true

  @moduletag :tmp_dir

  @mix_exs """
  defmodule MeuApp.MixProject do
    use Mix.Project

    defp deps do
      [
        {:phoenix, "~> 1.8"}
      ]
    end
  end
  """

  # Simula o `igniter.new` (cria o api/ mínimo) e registra cada comando.
  defp runner(fail_on \\ nil) do
    test = self()

    fn command, args, opts ->
      send(test, {:cmd, command, args, opts[:cd]})

      if hd(args) == "igniter.new" do
        api = Path.join(opts[:cd], "api")
        File.mkdir_p!(Path.join(api, "config"))
        File.write!(Path.join(api, "mix.exs"), @mix_exs)

        for env <- ~w(dev test),
            do:
              File.write!(
                Path.join(api, "config/#{env}.exs"),
                ~s|config :meu_app, MeuApp.Repo,\n  hostname: "localhost",\n|
              )
      end

      if fail_on && Enum.take(args, 1) == [fail_on], do: {"deu ruim", 1}, else: {"", 0}
    end
  end

  defp opts(dir, extra \\ []),
    do: HidraNew.options(Path.join(dir, "meu_app"), [hidra_path: "/hidra"] ++ extra)

  test "cria a raiz, o api/ com o Hidra e roda os passos em ordem", %{tmp_dir: dir} do
    assert {:ok, summary} = HidraNew.run(opts(dir), runner())

    root = Path.join(dir, "meu_app")

    for file <-
          ~w(AGENTS.md README.md docs/README.md docs/checkpoints/project-state.md docker-compose.yml .gitignore),
        do: assert(File.exists?(Path.join(root, file)), file)

    assert File.read!(Path.join(root, "api/mix.exs")) =~ ~s({:hidra, path: "/hidra"})

    assert_received {:cmd, "mix",
                     [
                       "igniter.new",
                       "api",
                       "--with",
                       "phx.new",
                       "--with-args=--app meu_app" | rest
                     ], ^root}

    assert "--no-git" in rest

    assert_received {:cmd, "mix",
                     [
                       "hidra.install",
                       "--realms",
                       "backoffice,product",
                       "--auth",
                       "password",
                       "--yes"
                     ], _}

    assert_received {:cmd, "mix", ["ash.codegen", "initial"], _}
    assert_received {:cmd, "mix", ["hidra.tidy"], _}
    assert_received {:cmd, "mix", ["hidra.openapi"], _}
    assert_received {:cmd, "git", ["init", "-q"], ^root}
    assert_received {:cmd, "docker", ["compose", "up", "-d", "--wait"], ^root}
    assert_received {:cmd, "mix", ["hidra.check"], _}

    assert summary.ok
    assert List.last(summary.steps) == "hidra.check"
  end

  test "--no-setup não sobe o Postgres e diz o que falta", %{tmp_dir: dir} do
    assert {:ok, summary} = HidraNew.run(opts(dir, setup: false), runner())
    refute_received {:cmd, "docker", _, _}
    assert "docker compose up -d --wait" in summary.next
  end

  test "--db-port vai para o compose e para dev e test", %{tmp_dir: dir} do
    assert {:ok, _} = HidraNew.run(opts(dir, db_port: 5433, setup: false), runner())
    root = Path.join(dir, "meu_app")

    assert File.read!(Path.join(root, "docker-compose.yml")) =~ ~s("5433:5432")
    assert File.read!(Path.join(root, "api/config/dev.exs")) =~ "port: 5433"
    assert File.read!(Path.join(root, "api/config/test.exs")) =~ "port: 5433"
  end

  test "para no primeiro passo que falha e diz qual foi", %{tmp_dir: dir} do
    assert {:error, "hidra.install", "deu ruim"} =
             HidraNew.run(opts(dir), runner("hidra.install"))

    refute_received {:cmd, "mix", ["ash.codegen" | _], _}
  end

  test "diretório que já tem arquivos não é usado", %{tmp_dir: dir} do
    root = Path.join(dir, "meu_app")
    File.mkdir_p!(root)
    File.write!(Path.join(root, "x"), "")

    assert {:error, "raiz do monorepo", message} = HidraNew.run(opts(dir), runner())
    assert message =~ "já existe"
  end

  test "sem --hidra-path, o Hidra vem do GitHub" do
    assert HidraNew.options("meu_app", []).hidra == {:github, "augustoedt/hidra"}
  end
end
