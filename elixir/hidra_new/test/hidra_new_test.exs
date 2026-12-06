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
        api = Path.join(opts[:cd], Enum.at(args, 1))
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

    mix = File.read!(Path.join(root, "api/mix.exs"))
    assert mix =~ ~s({:hidra, path: "/hidra", override: true})

    for package <- ~w(hidra_accounts hidra_rbac hidra_admin),
        do: assert(mix =~ ~s({:#{package}, path: "/#{package}", override: true}))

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
                       "--with",
                       "accounts,rbac,admin,api,audit",
                       "--realms",
                       "backoffice,product",
                       "--auth",
                       "password",
                       "--yes"
                     ], _}

    assert_received {:cmd, "mix", ["ash.codegen", "initial"], _}
    assert_received {:cmd, "mix", ["hidra.tidy"], _}
    assert_received {:cmd, "mix", ["hidra.openapi"], _}
    assert_received {:cmd, "mix", ["hidra.gen.web", "--mode", "bff", "--yes"], _}
    refute_received {:cmd, "mix", ["ash_typescript.codegen"], _}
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

    assert {:error, "raiz do projeto", message} = HidraNew.run(opts(dir), runner())
    assert message =~ "já existe"
  end

  test "sem --hidra-path, o Hidra vem do GitHub" do
    assert HidraNew.options("meu_app", []).hidra == {:github, "augustoedt/hidra"}
  end

  describe "--front-mode" do
    test "padrão bff com accounts e api; none tira o front", %{tmp_dir: dir} do
      assert opts(dir).front == "bff"
      assert opts(dir, front_mode: "none").front == nil
      assert opts(dir, with: "accounts,rbac").front == nil
      assert opts(dir, with: "accounts,typescript").front == "bff"
    end

    test "public com base escolhida, e o codegen do ash_typescript depois", %{tmp_dir: dir} do
      options = opts(dir, front_mode: "public", ui: "daisyui", with: "accounts,typescript")
      assert {:ok, summary} = HidraNew.run(options, runner())

      assert_received {:cmd, "mix",
                       ["hidra.gen.web", "--mode", "public", "--ui", "daisyui", "--yes"], _}

      assert_received {:cmd, "mix", ["ash_typescript.codegen"], _}
      assert summary.front.mode == "public"
    end

    test "com typescript e sem front, o cliente TypeScript nasce em priv/typescript", %{
      tmp_dir: dir
    } do
      options = opts(dir, front_mode: "none", with: "accounts,api,typescript")
      assert {:ok, summary} = HidraNew.run(options, runner())

      refute_received {:cmd, "mix", ["hidra.gen.web" | _], _}
      assert_received {:cmd, "mix", ["ash_typescript.codegen"], _}
      assert summary.front == nil
    end

    test "modo desconhecido ou front sem api param antes de criar", %{tmp_dir: dir} do
      assert {:error, "módulos", message} =
               HidraNew.run(opts(dir, front_mode: "spa"), runner())

      assert message =~ "Modos: bff, public, none"

      assert {:error, "módulos", message} =
               HidraNew.run(opts(dir, front_mode: "bff", with: "accounts,rbac"), runner())

      assert message =~ "accounts e api (ou typescript)"
      refute File.exists?(Path.join(dir, "meu_app"))
    end
  end

  describe "--layout single" do
    test "o Phoenix na raiz, com AGENTS.md, docs/ e compose junto do mix.exs; sem front por padrão",
         %{tmp_dir: dir} do
      root = Path.join(dir, "meu_app")
      assert {:ok, summary} = HidraNew.run(opts(dir, layout: "single"), runner())

      assert_received {:cmd, "mix", ["igniter.new", "meu_app" | _], ^dir}
      assert_received {:cmd, "mix", ["hidra.install" | _], ^root}
      refute_received {:cmd, "mix", ["hidra.gen.web" | _], _}

      for file <- ~w(mix.exs AGENTS.md README.md docs/README.md docker-compose.yml),
          do: assert(File.exists?(Path.join(root, file)), file)

      refute File.exists?(Path.join(root, "api"))
      refute File.read!(Path.join(root, "AGENTS.md")) =~ "cd api"
      assert File.read!(Path.join(root, "AGENTS.md")) =~ "deps/hidra/usage-rules/regras.md"
      assert summary.layout == "single"
      assert summary.front == nil
      assert summary.next == ["cd #{root}", "mix phx.server"]
    end

    test "o README do Phoenix continua, abaixo do do Hidra", %{tmp_dir: dir} do
      runner = runner()

      phoenix_readme = fn command, args, opts ->
        result = runner.(command, args, opts)

        if hd(args) == "igniter.new",
          do: File.write!(Path.join([opts[:cd], Enum.at(args, 1), "README.md"]), "# Phoenix\n")

        result
      end

      assert {:ok, _} = HidraNew.run(opts(dir, layout: "single"), phoenix_readme)
      readme = File.read!(Path.join(dir, "meu_app/README.md"))
      [hidra, phoenix] = String.split(readme, "\n---\n")
      assert hidra =~ "Phoenix, Ash e Hidra na raiz"
      assert phoenix =~ "# Phoenix"
    end

    test "com front pedido, o web/ nasce dentro do projeto", %{tmp_dir: dir} do
      root = Path.join(dir, "meu_app")
      options = opts(dir, layout: "single", front_mode: "bff")
      assert {:ok, summary} = HidraNew.run(options, runner())

      assert_received {:cmd, "mix", ["hidra.gen.web", "--mode", "bff", "--yes"], ^root}
      assert summary.front.mode == "bff"
    end

    test "layout desconhecido para antes de criar", %{tmp_dir: dir} do
      assert {:error, "módulos", message} = HidraNew.run(opts(dir, layout: "split"), runner())
      assert message =~ "Layouts: monorepo, single"
    end
  end

  describe "--with" do
    test "accounts,api: só as dependências desses módulos", %{tmp_dir: dir} do
      assert {:ok, summary} =
               HidraNew.run(opts(dir, with: "accounts,api", setup: false), runner())

      assert summary.modules == ["accounts", "api"]
      mix = File.read!(Path.join(dir, "meu_app/api/mix.exs"))
      assert mix =~ "hidra_accounts"
      refute mix =~ "hidra_rbac"

      assert_received {:cmd, "mix", ["igniter.new" | args], _}
      install = Enum.at(args, Enum.find_index(args, &(&1 == "--install")) + 1)
      assert install == "ash,ash_postgres,ash_phoenix,ash_authentication,ash_json_api"
      assert "--auth-strategy" in args

      assert_received {:cmd, "mix", ["hidra.install", "--with", "accounts,api" | _], _}
      assert_received {:cmd, "mix", ["hidra.openapi"], _}
    end

    test "admin traz accounts e rbac; sem api, não roda hidra.openapi", %{tmp_dir: dir} do
      assert {:ok, summary} = HidraNew.run(opts(dir, with: "admin", setup: false), runner())
      assert summary.modules == ["accounts", "rbac", "admin"]
      refute_received {:cmd, "mix", ["hidra.openapi"], _}
    end

    test "sem accounts, nada de autenticação no igniter.new", %{tmp_dir: dir} do
      assert {:ok, _} = HidraNew.run(opts(dir, with: "api", setup: false), runner())
      assert_received {:cmd, "mix", ["igniter.new" | args], _}
      refute "--auth-strategy" in args
      refute Enum.any?(args, &(&1 =~ "ash_authentication"))
      assert_received {:cmd, "mix", ["hidra.install", "--with", "api", "--yes"], _}
    end

    test "módulo desconhecido para antes de criar qualquer coisa", %{tmp_dir: dir} do
      assert {:error, "módulos", message} =
               HidraNew.run(opts(dir, with: "accounts,blog"), runner())

      assert message =~ "--with não conhece blog"
      refute File.exists?(Path.join(dir, "meu_app"))
    end
  end
end
