defmodule Hidra.Check do
  @moduledoc """
  Roda as verificações do `mix hidra.check`, da mais barata para a mais cara, e para na
  primeira etapa que falhar:

  1. `format`: `mix format --check-formatted`
  2. `compile`: exige o compilador `:boundary` em projeto Ash e roda
     `mix compile --warnings-as-errors --all-warnings` (inclui verifiers e Boundary)
  3. `credo`: `docs/no-silent-disable` (rodada pelo Hidra) e `mix credo --strict`
  4. `codegen`: `mix ash.codegen --check`, quando o projeto usa Ash
  5. `openapi`: `mix hidra.openapi --check`, quando o projeto tem router do AshJsonApi
  6. `test`: `mix test` (`mix test --stale` com `changed: true`)
  7. `web`: `bun run check` (svelte-check), `bun run lint` (Prettier e ESLint) e, quando existe,
     `bun run test` (Vitest) no `web/` do monorepo

  O resultado tem `status` (`"passed"` ou `"failed"`), a lista de `steps` e a lista de
  `findings` (`Hidra.Finding`).
  """

  alias Hidra.Check.Parse
  alias Hidra.Credo.Check.NoSilentDisable
  alias Hidra.Finding

  @steps ~w(format compile credo codegen openapi test web)
  @elixir_ext ~w(.ex .exs .heex)

  @type step :: %{name: String.t(), status: String.t(), detail: String.t() | nil}
  @type result :: %{status: String.t(), steps: [step()], findings: [Finding.t()]}

  @doc "Nomes das etapas, na ordem em que rodam."
  @spec steps() :: [String.t()]
  def steps, do: @steps

  @doc """
  Roda as etapas.

  Opções:

    * `:files` — lista de arquivos alterados (modo `--changed`); `nil` verifica tudo.
    * `:only` / `:skip` — nomes de etapas.
    * `:ash?` — se o projeto define domains Ash (liga `codegen` e a exigência do Boundary).
    * `:boundary?` — se o `mix.exs` tem o compilador `:boundary`.
    * `:modules` — módulos ligados no projeto (`Hidra.Modules`); padrão, todos. A etapa de um
      módulo desligado fica `skipped` (`openapi` é do módulo `api`).
    * `:root` — diretório do projeto Elixir (padrão: o atual).
    * `:runner` — função `(args, env) -> {saída, status}` que roda `mix`; usada nos testes.
    * `:on_step` — função chamada com o nome de cada etapa antes de ela rodar.
  """
  @spec run(keyword()) :: result()
  def run(opts \\ []) do
    root = opts[:root] || File.cwd!()

    ctx = %{
      files: opts[:files],
      ash?: Keyword.get(opts, :ash?, false),
      boundary?: Keyword.get(opts, :boundary?, false),
      modules: opts[:modules] || Hidra.Modules.names(),
      root: root,
      runner: opts[:runner] || fn args, env -> mix(args, env, root) end,
      web_runner: opts[:web_runner] || (&bun/2),
      on_step: opts[:on_step] || fn _ -> :ok end
    }

    selected = select(opts[:only], opts[:skip])

    {steps, findings} =
      Enum.reduce(@steps, {[], []}, fn name, acc -> advance(name, acc, selected, ctx) end)

    %{
      status: if(findings == [], do: "passed", else: "failed"),
      steps: Enum.reverse(steps),
      findings: findings
    }
  end

  @doc "Converte o resultado para o mapa da saída JSON."
  @spec to_map(result()) :: map()
  def to_map(result) do
    %{
      "status" => result.status,
      "steps" =>
        Enum.map(result.steps, fn step ->
          %{"name" => step.name, "status" => step.status, "detail" => step.detail}
        end),
      "findings" => Enum.map(result.findings, &Finding.to_map/1)
    }
  end

  defp advance(name, {steps, []}, selected, ctx) do
    if name in selected do
      ctx.on_step.(name)

      case run_step(name, ctx) do
        :ok -> {[step(name, "passed") | steps], []}
        {:skipped, why} -> {[step(name, "skipped", why) | steps], []}
        {:error, new} -> {[step(name, "failed") | steps], new}
      end
    else
      {[step(name, "skipped", "fora de --only/--skip") | steps], []}
    end
  end

  defp advance(name, {steps, findings}, _selected, _ctx) do
    {[step(name, "not_run", "etapa anterior falhou") | steps], findings}
  end

  defp select(only, skip) do
    base = if only in [nil, []], do: @steps, else: Enum.filter(@steps, &(&1 in only))
    Enum.reject(base, &(&1 in (skip || [])))
  end

  defp step(name, status, detail \\ nil), do: %{name: name, status: status, detail: detail}

  defp run_step("format", ctx) do
    with {:ok, files} <- elixir_files(ctx) do
      case ctx.runner.(["format", "--check-formatted" | files], []) do
        {_out, 0} -> :ok
        {out, _} -> {:error, Parse.format(out, ctx.root)}
      end
    end
  end

  defp run_step("compile", %{ash?: true, boundary?: false}),
    do: {:error, [Finding.from_rule("check/boundary-config", file: "mix.exs")]}

  defp run_step("compile", ctx) do
    case ctx.runner.(["compile", "--warnings-as-errors", "--all-warnings"], []) do
      {_out, 0} -> :ok
      {out, _} -> {:error, Parse.compile(out)}
    end
  end

  defp run_step("credo", ctx) do
    with {:ok, files} <- elixir_files(ctx),
         :ok <- credo_config(ctx.root),
         :ok <- silent_disable(files, ctx.root) do
      case ctx.runner.(["credo", "--strict", "--format", "json" | files], []) do
        {_out, 0} -> :ok
        {out, _} -> {:error, credo_findings(out)}
      end
    end
  end

  defp run_step("codegen", %{ash?: false}), do: {:skipped, "o projeto não usa Ash"}

  defp run_step("codegen", ctx) do
    case ctx.runner.(["ash.codegen", "--check"], []) do
      {_out, 0} -> :ok
      {out, _} -> {:error, [Finding.from_rule("check/codegen", detail: Parse.tail(out))]}
    end
  end

  defp run_step("openapi", ctx) do
    cond do
      :api not in ctx.modules ->
        {:skipped, "o módulo api não está ligado (config :hidra, :modules)"}

      json_api_router?(ctx.root) ->
        openapi_check(ctx)

      true ->
        {:skipped, "o projeto não tem router do AshJsonApi"}
    end
  end

  defp run_step("test", ctx) do
    args = if ctx.files, do: ["test", "--stale"], else: ["test"]

    case ctx.runner.(args, [{"MIX_ENV", "test"}]) do
      {_out, 0} -> :ok
      {out, _} -> {:error, Parse.test(out)}
    end
  end

  defp run_step("web", ctx) do
    case Enum.find([Path.join(ctx.root, "../web"), Path.join(ctx.root, "web")], &web_app?/1) do
      nil -> {:skipped, "o monorepo não tem web/ com package.json"}
      web -> web_check(ctx, Path.expand(web))
    end
  end

  defp web_app?(dir), do: File.regular?(Path.join(dir, "package.json"))

  defp web_check(ctx, web) do
    scripts = if web_script?(web, "test"), do: ["check", "lint", "test"], else: ["check", "lint"]

    findings =
      for script <- scripts,
          {out, status} = ctx.web_runner.(["run", script], web),
          status != 0 do
        Finding.from_rule("check/web",
          file: "web/",
          message: "`bun run #{script}` falhou.",
          detail: Parse.tail(out)
        )
      end

    if findings == [], do: :ok, else: {:error, findings}
  end

  defp web_script?(web, script) do
    case File.read(Path.join(web, "package.json")) do
      {:ok, content} -> content =~ ~s("#{script}":)
      _ -> false
    end
  end

  defp bun(args, cd) do
    if System.find_executable("bun"),
      do: System.cmd("bun", args, cd: cd, stderr_to_stdout: true),
      else: {"o front precisa do Bun (https://bun.sh) para as verificações", 1}
  end

  defp openapi_check(ctx) do
    case ctx.runner.(["hidra.openapi", "--check"], []) do
      {_out, 0} -> :ok
      {out, _} -> {:error, openapi_findings(out)}
    end
  end

  defp json_api_router?(root) do
    root
    |> Path.join("lib/**/*.ex")
    |> Path.wildcard()
    |> Enum.any?(&(File.read!(&1) =~ ~r/^\s*use AshJsonApi\.Router\b/m))
  end

  # A task imprime {"ok":false,"findings":[...]} na última linha.
  defp openapi_findings(out) do
    with line when is_binary(line) <- out |> String.split("\n", trim: true) |> List.last(),
         {:ok, %{"findings" => [_ | _] = findings}} <- Jason.decode(line) do
      Enum.map(findings, fn f ->
        Finding.from_rule(f["rule"] || "api/contract-versioned",
          file: f["file"],
          message: f["message"],
          detail: f["detail"]
        )
      end)
    else
      _ -> [Finding.from_rule("api/contract-versioned", detail: Parse.tail(out))]
    end
  end

  defp credo_findings(out) do
    case Parse.credo(out) do
      {:ok, []} -> [Finding.from_rule("check/credo", detail: Parse.tail(out))]
      {:ok, findings} -> findings
      {:error, detail} -> [Finding.from_rule("check/credo", detail: detail)]
    end
  end

  defp elixir_files(%{files: nil}), do: {:ok, []}

  defp elixir_files(%{files: files}) do
    case Enum.filter(files, &(Path.extname(&1) in @elixir_ext)) do
      [] -> {:skipped, "nenhum arquivo Elixir alterado"}
      files -> {:ok, files}
    end
  end

  defp credo_config(root) do
    path = Path.join(root, ".credo.exs")

    if File.regular?(path) and File.read!(path) =~ "Hidra.Credo" do
      :ok
    else
      {:error, [Finding.from_rule("check/credo-config", file: ".credo.exs")]}
    end
  end

  defp silent_disable(files, root) do
    files =
      case files do
        [] ->
          Path.wildcard(Path.join(root, "{lib,test,config}/**/*.{ex,exs}"))
          |> Enum.map(&Path.relative_to(&1, root))

        files ->
          files
      end

    findings =
      for file <- files,
          {line, trigger} <- NoSilentDisable.scan(File.read!(Path.join(root, file))) do
        Finding.from_rule("docs/no-silent-disable", file: file, line: line, detail: trigger)
      end

    if findings == [], do: :ok, else: {:error, findings}
  end

  defp mix(args, env, root) do
    System.cmd("mix", args, env: env, cd: root, stderr_to_stdout: true)
  end
end
