defmodule HidraNew do
  @moduledoc """
  Cria um projeto Hidra: um monorepo com o backend em `api/` (ADR 0007, `docs/spec/01-cli-e-templates.md`).

  Não faz perguntas: cada passo é um comando `mix` (ou `git`/`docker`) com as opções fixas, e o
  executor é injetável para os testes. Para no primeiro passo que falha e diz qual foi.
  """

  @install ~w(ash ash_postgres ash_phoenix ash_json_api ash_authentication ash_authentication_phoenix ash_paper_trail)

  @type opts :: %{
          name: String.t(),
          app: String.t(),
          path: String.t(),
          realms: String.t(),
          auth: String.t(),
          hidra: {:path, String.t()} | {:github, String.t()},
          db_port: pos_integer(),
          setup?: boolean()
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
      setup?: Keyword.get(parsed, :setup, true)
    }
  end

  @doc """
  Cria o projeto. Devolve `{:ok, resumo}` ou `{:error, passo, saída}` do primeiro passo que falhou.
  """
  @spec run(opts(), runner()) :: {:ok, map()} | {:error, String.t(), String.t()}
  def run(opts, runner \\ &system/3) do
    api = Path.join(opts.path, "api")

    steps =
      [
        {"raiz do monorepo", fn -> root(opts) end},
        {"phoenix e ash", fn -> cmd(runner, "mix", igniter_new(opts), opts.path) end},
        {"porta do banco", fn -> db_port(api, opts.db_port) end},
        {"dependência hidra", fn -> add_hidra(api, opts.hidra) end},
        {"deps.get", fn -> cmd(runner, "mix", ["deps.get"], api) end},
        {"hidra.install",
         fn ->
           cmd(
             runner,
             "mix",
             ["hidra.install", "--realms", opts.realms, "--auth", opts.auth, "--yes"],
             api
           )
         end},
        {"ash.codegen", fn -> cmd(runner, "mix", ["ash.codegen", "initial"], api) end},
        {"hidra.tidy", fn -> cmd(runner, "mix", ["hidra.tidy"], api) end},
        {"hidra.openapi", fn -> cmd(runner, "mix", ["hidra.openapi"], api) end},
        {"format", fn -> cmd(runner, "mix", ["format"], api) end},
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
      {"hidra.check", fn -> cmd(runner, "mix", ["hidra.check"], api) end}
    ]
  end

  defp summary(opts, done) do
    %{
      ok: true,
      path: opts.path,
      app: opts.app,
      steps: done,
      next:
        if opts.setup? do
          ["cd #{opts.name}/api", "mix phx.server"]
        else
          [
            "cd #{opts.name}",
            "docker compose up -d --wait",
            "cd api && mix ash.setup",
            "mix hidra.check"
          ]
        end
    }
  end

  @doc false
  def igniter_new(opts) do
    [
      "igniter.new",
      "api",
      "--with",
      "phx.new",
      "--with-args=--app #{opts.app}",
      "--install",
      Enum.join(@install, ","),
      "--auth-strategy",
      "password",
      "--no-git",
      "--yes"
    ]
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

  defp root(opts) do
    if File.exists?(opts.path) and File.ls!(opts.path) != [] do
      {:error,
       "#{opts.path} já existe e não está vazio. Escolha outro nome ou apague o diretório."}
    else
      File.mkdir_p!(opts.path)

      for {file, content} <- HidraNew.Templates.root(opts) do
        full = Path.join(opts.path, file)
        File.mkdir_p!(Path.dirname(full))
        File.write!(full, content)
      end

      :ok
    end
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

  @doc false
  def add_hidra(api, hidra) do
    mix = Path.join(api, "mix.exs")
    source = File.read!(mix)

    dep =
      case hidra do
        {:path, path} -> ~s({:hidra, path: #{inspect(path)}})
        {:github, repo} -> ~s({:hidra, github: #{inspect(repo)}, sparse: "elixir/hidra"})
      end

    cond do
      source =~ "{:hidra," ->
        :ok

      source =~ ~r/defp deps do\n\s*\[\n/ ->
        File.write!(
          mix,
          Regex.replace(~r/(defp deps do\n\s*\[\n)/, source, "\\1      #{dep},\n", global: false)
        )

        :ok

      true ->
        {:error, "não achei `defp deps do [` em #{mix}; acrescente #{dep} à mão."}
    end
  end
end
