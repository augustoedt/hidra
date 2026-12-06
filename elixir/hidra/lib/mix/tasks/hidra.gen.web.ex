defmodule Mix.Tasks.Hidra.Gen.Web do
  @shortdoc "Cria o front SvelteKit (web/) ao lado do api/, com login, sessão e área segura"

  @moduledoc """
  Cria o front SvelteKit do monorepo (fase 5, ADR 0025), rodando dentro de `api/`:

      mix hidra.gen.web                       # ../web (monorepo) ou web/ (single), bff, shadcn
      mix hidra.gen.web --mode public         # app estático (SPA, Capacitor), token no cliente
      mix hidra.gen.web --ui daisyui          # base: shadcn (padrão no bff), daisyui ou tailwind (padrão no public)
      mix hidra.gen.web --mode bff --ui shadcn --title "Meu App"

  Modos:

    * `bff` (padrão): o servidor do SvelteKit fala com a API; o token fica num cookie httpOnly e
      o navegador nunca o vê (`adapter-bun`, `hooks.server.ts`, `/logout` como form action).
    * `public`: app estático (`adapter-static` com fallback) que fala direto com a API; o token fica
      no cliente, com um ponto único de troca do armazenamento (`useTokenStore`). Com o módulo
      typescript, também o socket com reconexão. A origem do dev (`http://localhost:5173`) entra
      no `cors_origins` do `config/dev.exs`; a de produção é declarada à mão.

  Bases visuais (`--ui`), uma ou outra, todas sobre o Tailwind:

    * `tailwind` (padrão no `public`): classes do Tailwind direto, com `@tailwindcss/forms`.
    * `daisyui`: componentes por classe (`btn`, `card`, `input`) e o tema do app em
      `src/routes/theme.css` (cores, raios), para trocar sem mexer nas telas.
    * `shadcn` (padrão no `bff`, ADR 0025): componentes shadcn-svelte copiados para `src/lib/components/ui/` pelo
      `shadcn-svelte add` (fora do ESLint, como código de terceiro), com o `components.json` e o
      tema do preset padrão no `layout.css`. Outro preset: `shadcn-svelte init --preset <código>`.

  Passos:

  1. Sem `web/`, cria pelo `sv create` na versão fixada (TypeScript, Tailwind com typography e
     forms, Prettier, ESLint e o adaptador do modo), instalando com o Bun.
  2. Escreve os arquivos do Hidra por cima, sem sobrescrever o que já existe: sessão e login pela
     API, `/login`, logout (revoga o token) e a área segura `(app)` com shell e painel.
  3. Com o módulo typescript, acrescenta `zod`, `phoenix` e `@types/phoenix` em versões fixas e
     aponta a saída do `ash_typescript` para o front: `src/lib/server/ash/` no `bff` (só o
     servidor importa) e `src/lib/ash/` no `public`.
  4. Formata com o Prettier do próprio front.

  Precisa do Bun. Rodar de novo não muda os arquivos que já existem.
  """

  use Mix.Task

  @sv "1.7.1"
  @modes ~w(bff public)
  @uis ~w(tailwind daisyui shadcn)
  # Base padrão por modo: shadcn no bff (ADR 0025); no public, só Tailwind.
  @default_ui %{"bff" => "shadcn", "public" => "tailwind"}
  @daisyui "daisyui@5.8.1"
  @shadcn "shadcn-svelte@1.8.1"
  @shadcn_deps ~w(shadcn-svelte@1.8.1 bits-ui@2.21.0 @internationalized/date@3.12.4
                  tailwind-variants@3.3.1 tw-animate-css@1.4.0 cn@0.5.2 @lucide/svelte@1.76.0
                  @fontsource-variable/inter@5.3.0)
  @shadcn_components ~w(alert badge button card field input label separator)
  @ts_deps ["zod@3.23.8", "phoenix@1.7.14"]
  @ts_dev_deps ["@types/phoenix@1.6.6"]
  @default_rpc_output "priv/typescript/ash_rpc.ts"
  @generated %{"bff" => "src/lib/server/ash", "public" => "src/lib/ash"}
  @dev_origin "http://localhost:5173"

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} =
      OptionParser.parse!(argv,
        strict: [path: :string, mode: :string, ui: :string, title: :string, yes: :boolean]
      )

    mode = opts[:mode] || "bff"
    ui = opts[:ui] || Map.get(@default_ui, mode, "tailwind")
    check!(mode, ui)
    generate(Path.expand(opts[:path] || default_path()), mode, ui, opts[:title] || title())
  end

  # Monorepo: o Phoenix em `api/`, o front ao lado (`../web`). Single (ADR 0026): o front dentro
  # do projeto (`web/`).
  defp default_path,
    do: if(Path.basename(File.cwd!()) == "api", do: "../web", else: "web")

  defp check!(mode, ui) do
    cond do
      mode not in @modes ->
        Mix.raise("--mode #{mode} ainda não existe. Modos: #{Enum.join(@modes, ", ")}.")

      ui not in @uis ->
        Mix.raise("--ui #{ui} ainda não existe. Bases: #{Enum.join(@uis, ", ")}.")

      is_nil(System.find_executable("bun")) ->
        Mix.raise("O front precisa do Bun (https://bun.sh): instale e rode de novo.")

      true ->
        :ok
    end
  end

  defp generate(path, mode, ui, title) do
    unless File.dir?(path), do: create(path, mode)
    # Os add-ons de teste entram antes: os exemplos deles também saem em `remove_defaults`.
    vitest(path)
    playwright(path)
    remove_defaults(path, mode)
    if mode == "bff", do: bun_build(path)
    typescript? = typescript?()

    dirs =
      ["shared", mode, "ui/#{ui}/shared", "ui/#{ui}/#{mode}"] ++
        if(typescript? and mode == "public", do: ["public-typescript"], else: [])

    written =
      for dir <- dirs, reduce: [] do
        acc -> acc ++ copy(Path.join(templates(), dir), path, title: title)
      end

    ignore_generated(path, @generated[mode])
    tailwind_source(path)
    ui(path, ui)
    if mode == "public", do: public(path)
    if typescript?, do: typescript(path, mode)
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
        "vitest=usages:unit",
        "playwright=demo:no",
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
  # boas-vindas ocupa a rota "/" (a da área segura) e o `app.d.ts` vazio não tipa `locals` nem o `PageState`.
  @defaults [
    {"src/routes/+page.svelte", {:contains, "svelte.dev/docs/kit"}},
    {"src/app.d.ts", {:contains, "// interface Locals {}"}},
    {"playwright.config.ts", {:contains, "npm run build && npm run preview"}},
    {"src/routes/page.svelte.e2e.ts", {:contains, "has expected h1"}},
    {"src/routes/layout.css",
     {:equals,
      "@import 'tailwindcss';\n@plugin '@tailwindcss/forms';\n@plugin '@tailwindcss/typography';"}}
  ]

  defp remove_defaults(path, mode) do
    for default <- @defaults,
        {file, test, modes} = with_modes(default),
        mode in modes,
        file = Path.join(path, file),
        File.regular?(file) and untouched?(File.read!(file), test),
        do: File.rm!(file)
  end

  # Testes unitários do front (Vitest, projeto `server` do add-on): o `test` roda uma vez, sem
  # watch e sem passar pelo npm; o exemplo do add-on sai. Front de antes do Vitest ganha o add-on.
  defp vitest(path) do
    package = Path.join(path, "package.json")

    unless File.read!(package) =~ ~s("vitest"),
      do: bun!(["x", "sv@#{@sv}", "add", "vitest=usages:unit", "--install", "bun"], path)

    content = File.read!(package)

    if content =~ ~s("test": "npm run test:unit -- --run"),
      do:
        File.write!(
          package,
          String.replace(
            content,
            ~s("test": "npm run test:unit -- --run"),
            ~s("test": "vitest --run")
          )
        )

    example = Path.join(path, "src/lib/vitest-examples")

    if File.dir?(example) and Enum.all?(File.ls!(example), &(&1 =~ ~r/^greet/)),
      do: File.rm_rf!(example)
  end

  # Testes de ponta a ponta (Playwright): `test:e2e`, rodado com o backend de pé; o `test` fica só
  # com o Vitest (o que o `hidra.check` roda). Front de antes do Playwright ganha o add-on.
  defp playwright(path) do
    package = Path.join(path, "package.json")

    unless File.read!(package) =~ ~s("@playwright/test"),
      do: bun!(["x", "sv@#{@sv}", "add", "playwright=demo:no", "--install", "bun"], path)

    scripts =
      package
      |> File.read!()
      |> String.replace(~r/"test": "[^"]*"/, ~s("test": "vitest --run"), global: false)
      |> String.replace(~r/"test:e2e": "[^"]*"/, ~s("test:e2e": "playwright test"), global: false)

    File.write!(package, scripts)
    e2e_in_tsconfig(path)
  end

  # O `tsconfig.json` do `sv` lista o que entra na checagem de tipos (e no ESLint com tipos): sem
  # `e2e`, o lint falha nos testes de ponta a ponta.
  defp e2e_in_tsconfig(path) do
    tsconfig = Path.join(path, "tsconfig.json")
    content = if File.regular?(tsconfig), do: File.read!(tsconfig), else: ""

    if content =~ ~s("src",) and not (content =~ ~s("e2e")),
      do:
        File.write!(
          tsconfig,
          String.replace(content, ~s("src",), ~s("src",\n\t\t"e2e",), global: false)
        )
  end

  defp with_modes({file, test}), do: {file, test, @modes}
  defp with_modes(default), do: default

  defp untouched?(content, {:contains, marker}), do: content =~ marker
  defp untouched?(content, {:equals, original}), do: String.trim(content) == original

  # O TypeScript gerado pelo ash_typescript fica versionado, mas fora do Prettier e do ESLint.
  defp ignore_generated(path, generated) do
    prettier = Path.join(path, ".prettierignore")

    if File.regular?(prettier) and not (File.read!(prettier) =~ generated),
      do:
        File.write!(
          prettier,
          File.read!(prettier) <> "\n# Gerado pelo ash_typescript\n/#{generated}/\n"
        )

    ignore_eslint(path, generated)
  end

  defp ignore_eslint(path, generated) do
    eslint = Path.join(path, "eslint.config.js")

    if File.regular?(eslint) and not (File.read!(eslint) =~ generated) do
      File.write!(
        eslint,
        String.replace(
          File.read!(eslint),
          "includeIgnoreFile(gitignorePath),",
          "includeIgnoreFile(gitignorePath),\n\t{ ignores: ['#{generated}/'] },",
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

  # O `adapter-bun` só faz o build rodando no Bun (`bun --bun`); com `vite build` puro ele falha.
  defp bun_build(path) do
    package = Path.join(path, "package.json")

    if File.regular?(package) and File.read!(package) =~ ~s("build": "vite build") do
      File.write!(
        package,
        String.replace(
          File.read!(package),
          ~s("build": "vite build"),
          ~s("build": "bun --bun vite build")
        )
      )
    end
  end

  defp ui(_path, "tailwind"), do: :ok

  defp ui(path, "daisyui") do
    package = File.read!(Path.join(path, "package.json"))
    unless package =~ ~s("daisyui"), do: bun!(["add", "-d", @daisyui], path)
    without_forms(path)
  end

  defp ui(path, "shadcn") do
    package = File.read!(Path.join(path, "package.json"))
    unless package =~ ~s("bits-ui"), do: bun!(["add", "-d" | @shadcn_deps], path)
    without_forms(path)

    missing =
      Enum.reject(@shadcn_components, &File.dir?(Path.join(path, "src/lib/components/ui/#{&1}")))

    if missing != [], do: bun!(["x", @shadcn, "add" | missing] ++ ["--yes"], path)
    ignore_eslint(path, "src/lib/components/ui")
  end

  # O `@tailwindcss/forms` reestiliza inputs e briga com os do daisyUI e do shadcn.
  defp without_forms(path) do
    package = File.read!(Path.join(path, "package.json"))
    css = Path.join(path, "src/routes/layout.css")

    if package =~ ~s("@tailwindcss/forms") and not (File.read!(css) =~ "@tailwindcss/forms"),
      do: bun!(["remove", "@tailwindcss/forms"], path)
  end

  defp typescript? do
    File.regular?("mix.exs") and File.read!("mix.exs") =~ ":ash_typescript"
  end

  # Modo public: o app é estático (fallback para as rotas do cliente) e a origem do dev entra no
  # CORS do backend, que só libera as origens declaradas.
  defp public(path) do
    vite = Path.join(path, "vite.config.ts")

    if File.regular?(vite) and File.read!(vite) =~ "adapter: adapter()" do
      File.write!(
        vite,
        String.replace(
          File.read!(vite),
          "adapter: adapter()",
          "adapter: adapter({ fallback: 'index.html' })"
        )
      )
    end

    dev = "config/dev.exs"

    if File.regular?(dev) and not (File.read!(dev) =~ "cors_origins") do
      File.write!(
        dev,
        File.read!(dev) <>
          "\n# Origem do front em modo public no dev (mix hidra.gen.web --mode public).\n" <>
          "config :hidra, cors_origins: [#{inspect(@dev_origin)}]\n"
      )
    end
  end

  defp typescript(path, mode) do
    package = File.read!(Path.join(path, "package.json"))
    unless package =~ ~s("zod"), do: bun!(["add" | @ts_deps], path)
    unless package =~ ~s("@types/phoenix"), do: bun!(["add", "-d" | @ts_dev_deps], path)
    rpc_output(path, @generated[mode])
  end

  # O TypeScript do ash_typescript vai para dentro do front: no `bff`, em `src/lib/server/ash/`
  # (só o servidor importa, ADR 0004); no `public`, em `src/lib/ash/`.
  defp rpc_output(path, generated) do
    config = "config/config.exs"

    target =
      Path.relative_to(Path.join([path, generated, "ash_rpc.ts"]), File.cwd!(), force: true)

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
