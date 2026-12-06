defmodule HidraNew do
  @moduledoc """
  Cria um projeto Hidra: um monorepo com o backend em `api/` (ADR 0007, `docs/spec/01-cli-e-templates.md`).

  Não faz perguntas: cada passo é um comando `mix` (ou `git`/`docker`) com as opções fixas, e o
  executor é injetável para os testes. Para no primeiro passo que falha e diz qual foi.
  """

  # Módulos do Hidra (ADR 0021): dependências entre eles e o que cada um instala no `igniter.new`.
  # O archive não carrega o pacote `hidra`, então a tabela é repetida aqui; o `hidra.install`
  # confere de novo com `Hidra.Modules`.
  @base ~w(ash ash_postgres ash_phoenix)
  @modules %{
    "accounts" => %{requires: [], deps: ~w(ash_authentication)},
    "rbac" => %{requires: ~w(accounts), deps: []},
    "admin" => %{requires: ~w(accounts rbac), deps: ~w(ash_authentication_phoenix)},
    "api" => %{requires: [], deps: ~w(ash_json_api)},
    "audit" => %{requires: [], deps: ~w(ash_paper_trail)},
    "tenant" => %{requires: [], deps: []},
    # O ash_typescript entra pelo instalador do Hidra (hidra.typescript.install), não pelo
    # `--install` do igniter.new, que rodaria o instalador dele (rotas no pipeline do navegador).
    "typescript" => %{requires: [], deps: []},
    # O ash_rate_limiter e o hammer entram pelo hidra.ratelimit.install.
    "ratelimit" => %{requires: [], deps: []},
    # O ash_storage entra pelo hidra.storage.install (fixado num commit do GitHub).
    "storage" => %{requires: [], deps: []}
  }
  @order ~w(accounts rbac admin api audit tenant typescript ratelimit storage)
  @default ~w(accounts rbac admin api audit)

  @type opts :: %{
          name: String.t(),
          app: String.t(),
          path: String.t(),
          realms: String.t(),
          auth: String.t(),
          hidra: {:path, String.t()} | {:github, String.t()},
          db_port: pos_integer(),
          modules: [String.t()],
          setup?: boolean(),
          front: String.t() | nil,
          ui: String.t() | nil,
          layout: String.t()
        }

  @typedoc "Executa `cmd` com `args` em `cd`; devolve `{saída, status}`."
  @type runner :: (String.t(), [String.t()], keyword() -> {String.t(), non_neg_integer()})

  @doc "Opções a partir do argv já lido (`OptionParser`)."
  @spec options(String.t(), keyword()) :: opts()
  def options(name, parsed) do
    app = parsed[:app] || name |> Path.basename() |> Macro.underscore()

    %{
      name: name,
      app: app,
      path: Path.expand(name),
      realms: parsed[:realms] || "backoffice,product",
      auth: parsed[:auth] || "password",
      hidra:
        if(path = parsed[:hidra_path],
          do: {:path, Path.expand(path)},
          else: {:github, "augustoedt/hidra"}
        ),
      db_port: parsed[:db_port] || 5432,
      modules: parsed[:with] |> split_with() |> resolve(),
      setup?: Keyword.get(parsed, :setup, true),
      ui: parsed[:ui],
      layout: parsed[:layout] || "monorepo"
    }
    |> then(&Map.put(&1, :front, front_mode(parsed[:front_mode], &1)))
  end

  @layouts ~w(monorepo single)

  @front_modes ~w(bff public)

  # O front precisa da sessão pela API (`GET /api/session`): accounts com api ou typescript.
  # No layout single o caso típico é a API sozinha: front só quando pedido (ADR 0026).
  defp front_mode("none", _opts), do: nil
  defp front_mode(nil, %{layout: "single"}), do: nil
  defp front_mode(nil, opts), do: if(front?(opts.modules), do: "bff")
  defp front_mode(mode, _opts), do: mode

  defp front?(modules),
    do: "accounts" in modules and Enum.any?(~w(api typescript), &(&1 in modules))

  defp split_with(nil), do: @default
  defp split_with(csv), do: csv |> String.split(",", trim: true) |> Enum.map(&String.trim/1)

  @doc """
  Módulos pedidos com as dependências, na ordem de instalação. Nome desconhecido fica na lista
  para o `validate/1` recusar com a lista dos que existem.
  """
  @spec resolve([String.t()]) :: [String.t()]
  def resolve(names) do
    known = Enum.flat_map(names, &[&1 | get_in(@modules, [&1, :requires]) || []]) |> Enum.uniq()
    Enum.filter(@order, &(&1 in known)) ++ Enum.reject(known, &(&1 in @order))
  end

  @doc "Erro com a correção quando `--with` tem módulo desconhecido."
  @spec validate(opts()) :: :ok | {:error, String.t()}
  def validate(opts) do
    unknown = Enum.reject(opts.modules, &Map.has_key?(@modules, &1))

    cond do
      unknown != [] ->
        {:error,
         "--with não conhece #{Enum.join(unknown, ", ")}. Módulos: #{Enum.join(@order, ", ")}."}

      opts.layout not in @layouts ->
        {:error, "--layout #{opts.layout} não existe. Layouts: monorepo, single."}

      opts.front not in [nil | @front_modes] ->
        {:error, "--front-mode #{opts.front} não existe. Modos: bff, public, none."}

      opts.front && not front?(opts.modules) ->
        {:error,
         "o front precisa de accounts e api (ou typescript) no --with; ou use --front-mode none."}

      opts.front && is_nil(System.find_executable("bun")) ->
        {:error, "o front precisa do Bun (https://bun.sh): instale, ou use --front-mode none."}

      true ->
        :ok
    end
  end

  @doc """
  Cria o projeto. Devolve `{:ok, resumo}` ou `{:error, passo, saída}` do primeiro passo que falhou.
  """
  @spec run(opts(), runner()) :: {:ok, map()} | {:error, String.t(), String.t()}
  def run(opts, runner \\ &system/3) do
    api = api_dir(opts)

    steps =
      [
        {"módulos", fn -> validate(opts) end},
        {"raiz do projeto", fn -> root(opts) end},
        {"phoenix e ash", fn -> cmd(runner, "mix", igniter_new(opts), igniter_cd(opts)) end},
        {"arquivos da raiz", fn -> root_files(opts) end},
        {"porta do banco", fn -> db_port(api, opts.db_port) end},
        {"dependência hidra", fn -> add_hidra(api, opts.hidra, opts.modules) end},
        {"deps.get", fn -> cmd(runner, "mix", ["deps.get"], api) end},
        {"hidra.install", fn -> cmd(runner, "mix", hidra_install(opts), api) end},
        {"ash.codegen", fn -> cmd(runner, "mix", ["ash.codegen", "initial"], api) end},
        {"hidra.tidy", fn -> cmd(runner, "mix", ["hidra.tidy"], api) end},
        {"hidra.openapi",
         fn ->
           if "api" in opts.modules, do: cmd(runner, "mix", ["hidra.openapi"], api), else: :ok
         end},
        {"format", fn -> cmd(runner, "mix", ["format"], api) end},
        {"front (hidra.gen.web)",
         fn -> if opts.front, do: cmd(runner, "mix", gen_web(opts), api), else: :ok end},
        # Com o módulo typescript, o cliente nasce pronto: no front (o hidra.gen.web aponta a saída
        # para ele) ou, sem front, em priv/typescript/.
        {"ash_typescript.codegen",
         fn ->
           if "typescript" in opts.modules,
             do: cmd(runner, "mix", ["ash_typescript.codegen"], api),
             else: :ok
         end},
        {"git", fn -> git(runner, opts.path) end}
      ] ++ if(opts.setup?, do: setup_steps(runner, opts, api), else: [])

    Enum.reduce_while(steps, {:ok, []}, fn {name, step}, {:ok, done} ->
      case step.() do
        :ok -> {:cont, {:ok, done ++ [name]}}
        {:error, output} -> {:halt, {:error, name, output}}
      end
    end)
    |> case do
      {:ok, done} -> {:ok, summary(opts, done)}
      error -> error
    end
  end

  defp setup_steps(runner, opts, api) do
    [
      {"postgres (docker compose)",
       fn -> cmd(runner, "docker", ["compose", "up", "-d", "--wait"], opts.path) end},
      {"ash.setup", fn -> cmd(runner, "mix", ["ash.setup"], api) end},
      # O `ash.setup` não roda o seed (só o alias `setup` roda): os papéis e a conta de dono de dev.
      {"seeds", fn -> cmd(runner, "mix", ["run", "priv/repo/seeds.exs"], api) end},
      {"hidra.check", fn -> cmd(runner, "mix", ["hidra.check"], api) end}
    ]
  end

  defp summary(opts, done) do
    %{
      ok: true,
      path: opts.path,
      app: opts.app,
      modules: opts.modules,
      steps: done,
      next:
        if opts.setup? do
          ["cd #{api_rel(opts)}", "mix phx.server"]
        else
          [
            "cd #{opts.name}",
            "docker compose up -d --wait",
            "#{HidraNew.Templates.cd(opts)}mix ash.setup && mix run priv/repo/seeds.exs",
            "mix hidra.check"
          ]
        end,
      layout: opts.layout,
      front:
        if(opts.front,
          do: %{
            mode: opts.front,
            run: "cd #{opts.name}/web && cp .env.example .env && bun run dev",
            e2e: "cd #{opts.name}/web && E2E_EMAIL=... E2E_PASSWORD=... bun run test:e2e"
          }
        ),
      dev_account:
        if("rbac" in opts.modules,
          do:
            "conta de dono para desenvolvimento: email e senha em " <>
              HidraNew.Templates.at(opts, "priv/repo/seeds.exs")
        )
    }
  end

  @doc false
  def gen_web(opts) do
    ui = if opts.ui, do: ["--ui", opts.ui], else: []
    ["hidra.gen.web", "--mode", opts.front] ++ ui ++ ["--yes"]
  end

  @doc false
  def igniter_new(opts) do
    deps = @base ++ Enum.flat_map(opts.modules, &(get_in(@modules, [&1, :deps]) || []))
    auth = if "accounts" in opts.modules, do: ["--auth-strategy", "password"], else: []

    ["igniter.new", igniter_name(opts), "--with", "phx.new", "--with-args=--app #{opts.app}"] ++
      ["--install", Enum.join(deps, ",")] ++ auth ++ ["--no-git", "--yes"]
  end

  defp api_rel(%{layout: "single"} = opts), do: opts.name
  defp api_rel(opts), do: Path.join(opts.name, "api")

  # Monorepo: o Phoenix em `<projeto>/api`. Single: o próprio `<projeto>` (ADR 0026).
  @doc false
  def api_dir(%{layout: "single"} = opts), do: opts.path
  def api_dir(opts), do: Path.join(opts.path, "api")

  defp igniter_name(%{layout: "single"} = opts), do: Path.basename(opts.path)
  defp igniter_name(_opts), do: "api"

  defp igniter_cd(%{layout: "single"} = opts), do: Path.dirname(opts.path)
  defp igniter_cd(opts), do: opts.path

  @doc false
  def hidra_install(opts) do
    modules = if opts.modules == [], do: "core", else: Enum.join(opts.modules, ",")

    accounts =
      if "accounts" in opts.modules, do: ["--realms", opts.realms, "--auth", opts.auth], else: []

    ["hidra.install", "--with", modules] ++ accounts ++ ["--yes"]
  end

  defp cmd(runner, command, args, cd) do
    case runner.(command, args, cd: cd) do
      {_output, 0} -> :ok
      {output, _status} -> {:error, tail(output)}
    end
  end

  defp tail(output), do: output |> String.split("\n") |> Enum.take(-30) |> Enum.join("\n")

  defp system(command, args, opts),
    do: System.cmd(command, args, Keyword.merge([stderr_to_stdout: true], opts))

  # O gerador do Phoenix pode deixar um `api/.git` vazio mesmo com `--no-git`; o repositório é
  # um só, na raiz. Só apaga se não houver commit nele.
  defp git(runner, path) do
    nested = Path.join(path, "api/.git")

    if File.dir?(nested) and
         runner.("git", ["rev-parse", "--verify", "HEAD"], cd: Path.join(path, "api")) |> elem(1) !=
           0,
       do: File.rm_rf!(nested)

    with :ok <- cmd(runner, "git", ["init", "-q"], path),
         :ok <- cmd(runner, "git", ["add", "-A"], path) do
      cmd(runner, "git", ["commit", "-q", "-m", "Projeto criado pelo mix hidra.new"], path)
    end
  end

  # -- arquivos ------------------------------------------------------------------------------

  # O diretório tem que estar livre. No monorepo ele nasce aqui; no single, o `igniter.new` o cria
  # (um diretório vazio que já exista sai do caminho).
  defp root(opts) do
    cond do
      File.exists?(opts.path) and File.ls!(opts.path) != [] ->
        {:error,
         "#{opts.path} já existe e não está vazio. Escolha outro nome ou apague o diretório."}

      opts.layout == "single" ->
        if File.dir?(opts.path), do: File.rmdir!(opts.path)
        File.mkdir_p!(Path.dirname(opts.path))
        :ok

      true ->
        File.mkdir_p!(opts.path)
        :ok
    end
  end

  # `AGENTS.md`, `docs/`, `docker-compose.yml` e o README do Hidra. No single, o README do
  # Phoenix continua, abaixo do nosso.
  defp root_files(opts) do
    for {file, content} <- HidraNew.Templates.root(opts) do
      full = Path.join(opts.path, file)
      File.mkdir_p!(Path.dirname(full))

      content =
        if file == "README.md" and File.exists?(full),
          do: content <> "\n---\n\n" <> File.read!(full),
          else: content

      File.write!(full, content)
    end

    :ok
  end

  # O Phoenix gera o banco em localhost:5432; outra porta vai para dev e test.
  @doc false
  def db_port(_api, 5432), do: :ok

  def db_port(api, port) do
    for env <- ~w(dev test) do
      file = Path.join(api, "config/#{env}.exs")
      source = File.read!(file)

      unless source =~ "port: #{port}" do
        File.write!(
          file,
          String.replace(
            source,
            ~s(hostname: "localhost",),
            ~s(hostname: "localhost",\n  port: #{port},),
            global: false
          )
        )
      end
    end

    :ok
  end

  # Pacotes do Hidra por módulo (ADR 0021); `api` e `audit` estão no próprio `hidra`.
  @packages %{
    "accounts" => "hidra_accounts",
    "rbac" => "hidra_rbac",
    "admin" => "hidra_admin",
    "tenant" => "hidra_tenant"
  }

  @doc false
  # `override: true`: os pacotes declaram uns aos outros por `path` (`../hidra`), que no projeto
  # cai em `deps/hidra`; sem o override o Mix acusa definições divergentes.
  def add_hidra(api, hidra, modules \\ []) do
    mix = Path.join(api, "mix.exs")
    source = File.read!(mix)
    packages = ["hidra" | for(m <- modules, p = @packages[m], do: p)]
    deps = Enum.map_join(packages, "", &"      #{dep(&1, hidra)},\n")

    cond do
      source =~ "{:hidra," ->
        :ok

      source =~ ~r/defp deps do\n\s*\[\n/ ->
        File.write!(
          mix,
          Regex.replace(~r/(defp deps do\n\s*\[\n)/, source, "\\1" <> deps, global: false)
        )

        :ok

      true ->
        {:error, "não achei `defp deps do [` em #{mix}; acrescente à mão:\n" <> deps}
    end
  end

  defp dep(package, {:path, path}),
    do:
      ~s({:#{package}, path: #{inspect(Path.join(Path.dirname(path), package))}, override: true})

  defp dep(package, {:github, repo}),
    do: ~s({:#{package}, github: #{inspect(repo)}, sparse: "elixir/#{package}", override: true})
end
