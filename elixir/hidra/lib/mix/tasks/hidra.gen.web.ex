defmodule Mix.Tasks.Hidra.Gen.Web do
  @shortdoc "Cria o front SvelteKit (web/) ao lado do api/, com login, sessão e área segura"

  @moduledoc """
  Cria o front SvelteKit do monorepo (fase 5, ADR 0025), rodando dentro de `api/`:

      mix hidra.gen.web                       # ../web, modo bff, base tailwind
      mix hidra.gen.web --mode bff --ui tailwind --title "Meu App"

  1. Sem `web/`, cria pelo `sv create` na versão fixada (TypeScript, Tailwind com typography e
     forms, Prettier, ESLint, adaptador bun no `bff`), instalando com o Bun.
  2. Escreve os arquivos do Hidra por cima, sem sobrescrever o que já existe: sessão e login pela
     API, `hooks.server.ts`, `/login`, `/logout` (revoga o token) e a área segura `(app)`.
  3. Com o módulo typescript, acrescenta `zod`, `phoenix` e `@types/phoenix` em versões fixas e
     aponta a saída do `ash_typescript` para `web/src/lib/server/ash/` (só o servidor importa).
  4. Formata com o Prettier do próprio front.

  Precisa do Bun. Rodar de novo não muda os arquivos que já existem.
  """

  use Mix.Task

  @sv "1.7.1"
  @modes ~w(bff)
  @uis ~w(tailwind)
  @ts_deps ["zod@3.23.8", "phoenix@1.7.14"]
  @ts_dev_deps ["@types/phoenix@1.6.6"]
  @default_rpc_output "priv/typescript/ash_rpc.ts"
  @generated "src/lib/server/ash"

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} =
      OptionParser.parse!(argv,
        strict: [path: :string, mode: :string, ui: :string, title: :string, yes: :boolean]
      )

    path = Path.expand(opts[:path] || "../web")
    mode = opts[:mode] || "bff"
    ui = opts[:ui] || "tailwind"

    cond do
      mode not in @modes ->
        Mix.raise("--mode #{mode} ainda não existe. Modos: #{Enum.join(@modes, ", ")}.")

      ui not in @uis ->
        Mix.raise("--ui #{ui} ainda não existe. Bases: #{Enum.join(@uis, ", ")}.")

      is_nil(System.find_executable("bun")) ->
        Mix.raise("O front precisa do Bun (https://bun.sh): instale e rode de novo.")

      true ->
        generate(path, mode, ui, opts[:title] || title())
    end
  end

  defp generate(path, mode, ui, title) do
    unless File.dir?(path), do: create(path, mode)
    remove_defaults(path)

    written =
      for dir <- ["shared", mode, "ui/#{ui}"], reduce: [] do
        acc -> acc ++ copy(Path.join(templates(), dir), path, title: title)
      end

    ignore_generated(path)
    tailwind_source(path)
    typescript? = typescript?()
    if typescript?, do: typescript(path)
    bun!(["run", "format"], path)

    Mix.shell().info(
      JSON.encode!(%{
        ok: true,
        path: path,
        mode: mode,
        ui: ui,
        written: written,
        typescript: typescript?,
        next: ["cd #{Path.relative_to_cwd(path)} && cp .env.example .env && bun run dev"]
      })
    )
  end

  defp create(path, mode) do
    adapter = if mode == "bff", do: "bun", else: "static"

    bun!(
      [
        "x",
        "sv@#{@sv}",
        "create",
        Path.basename(path),
        "--template",
        "minimal",
        "--types",
        "ts",
        "--add",
        "prettier",
        "eslint",
        "tailwindcss=plugins:typography,forms",
        "sveltekit-adapter=adapter:#{adapter}",
        "--install",
        "bun"
      ],
      Path.dirname(path)
    )
  end

  # Copia os templates sem sobrescrever; `.eex` é renderizado com os assigns.
  defp copy(from, to, assigns) do
    for source <- Path.wildcard(Path.join(from, "**/*"), match_dot: true),
        File.regular?(source),
        target =
          Path.join(to, source |> Path.relative_to(from) |> String.replace_suffix(".eex", "")),
        not File.exists?(target) do
      File.mkdir_p!(Path.dirname(target))

      content =
        if String.ends_with?(source, ".eex"),
          do: EEx.eval_file(source, assigns: assigns),
          else: File.read!(source)

      File.write!(target, content)
      Path.relative_to(target, to)
    end
  end

  # Arquivos do `sv create` que o Hidra substitui, só enquanto estão intocados: a página de
  # boas-vindas ocupa a rota "/" (a da área segura) e o `app.d.ts` vazio não tipa `locals`.
  @defaults %{
    "src/routes/+page.svelte" => "svelte.dev/docs/kit",
    "src/app.d.ts" => "// interface Locals {}"
  }

  defp remove_defaults(path) do
    for {file, marker} <- @defaults,
        file = Path.join(path, file),
        File.regular?(file) and File.read!(file) =~ marker,
        do: File.rm!(file)
  end

  # O TypeScript gerado pelo ash_typescript fica versionado, mas fora do Prettier e do ESLint.
  defp ignore_generated(path) do
    prettier = Path.join(path, ".prettierignore")

    if File.regular?(prettier) and not (File.read!(prettier) =~ @generated),
      do:
        File.write!(
          prettier,
          File.read!(prettier) <> "\n# Gerado pelo ash_typescript\n/#{@generated}/\n"
        )

    eslint = Path.join(path, "eslint.config.js")

    if File.regular?(eslint) and not (File.read!(eslint) =~ @generated) do
      File.write!(
        eslint,
        String.replace(
          File.read!(eslint),
          "includeIgnoreFile(gitignorePath),",
          "includeIgnoreFile(gitignorePath),\n\t{ ignores: ['#{@generated}/'] },",
          global: false
        )
      )
    end
  end

  # Sem `@source` explícito, o Tailwind do dev server (4.3 com Vite 8) não leva ao navegador as
  # classes de um arquivo criado depois que o servidor subiu; com ele, o `src/` inteiro é varrido.
  defp tailwind_source(path) do
    css = Path.join(path, "src/routes/layout.css")

    if File.regular?(css) and not (File.read!(css) =~ "@source") do
      File.write!(
        css,
        String.replace(
          File.read!(css),
          "@import 'tailwindcss';",
          "@import 'tailwindcss';\n@source '../';",
          global: false
        )
      )
    end
  end

  defp typescript? do
    File.regular?("mix.exs") and File.read!("mix.exs") =~ ":ash_typescript"
  end

  defp typescript(path) do
    package = File.read!(Path.join(path, "package.json"))
    unless package =~ ~s("zod"), do: bun!(["add" | @ts_deps], path)
    unless package =~ ~s("@types/phoenix"), do: bun!(["add", "-d" | @ts_dev_deps], path)
    rpc_output(path)
  end

  # O TypeScript do ash_typescript vai para `web/src/lib/server/ash/`: só o servidor importa (ADR 0004).
  defp rpc_output(path) do
    config = "config/config.exs"

    target =
      Path.relative_to(Path.join(path, "src/lib/server/ash/ash_rpc.ts"), File.cwd!(), force: true)

    if File.regular?(config) and File.read!(config) =~ @default_rpc_output do
      File.write!(config, String.replace(File.read!(config), @default_rpc_output, target))
    end
  end

  defp bun!(args, cd) do
    case System.cmd("bun", args, cd: cd, stderr_to_stdout: true) do
      {_out, 0} -> :ok
      {out, status} -> Mix.raise("bun #{Enum.join(args, " ")} falhou (#{status}):\n#{out}")
    end
  end

  defp templates, do: Path.join(:code.priv_dir(:hidra), "templates/sveltekit")

  defp title do
    Mix.Project.config()[:app]
    |> to_string()
    |> String.split("_")
    |> Enum.map_join(" ", &String.capitalize/1)
  end
end
