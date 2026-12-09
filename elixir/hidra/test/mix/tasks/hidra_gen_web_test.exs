defmodule Mix.Tasks.Hidra.Gen.WebTest do
  # Escreve os arquivos do Hidra num web/ que já existe (o `sv create` fica para o cenário Docker).
  use ExUnit.Case, async: false

  alias Mix.Tasks.Hidra.Gen.Web

  @moduletag :integration
  @moduletag :tmp_dir

  setup %{tmp_dir: tmp} do
    web = Path.join(tmp, "web")
    File.mkdir_p!(Path.join(web, "src/routes"))

    File.write!(
      Path.join(web, "package.json"),
      ~s|{"scripts": {"format": "true"}, "devDependencies": {"vitest": "5", "@playwright/test": "1"}}|
    )

    File.write!(Path.join(web, "src/app.d.ts"), "// interface Locals {}\n")
    File.write!(Path.join(web, "src/routes/layout.css"), "@import 'tailwindcss';\n")

    File.write!(
      Path.join(web, "src/routes/+page.svelte"),
      "<a href=\"https://svelte.dev/docs/kit\">\n"
    )

    %{web: web}
  end

  test "escreve sessão, login, logout e área segura com o título", %{web: web} do
    Web.run(["--path", web, "--ui", "tailwind", "--title", "Meu Teste"])

    for file <- ~w[src/hooks.server.ts src/env.ts src/lib/server/auth.ts src/lib/server/rpc.ts
                   src/routes/login/+page.server.ts src/routes/logout/+page.server.ts
                   src/routes/(app)/+layout.server.ts src/routes/(app)/+page.svelte],
        do: assert(File.regular?(Path.join(web, file)), file)

    refute File.exists?(Path.join(web, "src/routes/+page.svelte"))
    assert File.read!(Path.join(web, "src/app.d.ts")) =~ "session: Session | null"
    assert File.read!(Path.join(web, "src/routes/login/+page.svelte")) =~ "Meu Teste"
    refute File.read!(Path.join(web, "src/routes/login/+page.svelte")) =~ "<%="
    assert File.read!(Path.join(web, "src/routes/layout.css")) =~ "@source '../';"
  end

  test "modo public: token no cliente, sem servidor, adapter com fallback", %{web: web} do
    File.write!(Path.join(web, "vite.config.ts"), "adapter: adapter()\n")
    Web.run(["--path", web, "--mode", "public", "--title", "Meu Teste"])

    for file <- ~w[src/env.ts src/lib/config.ts src/lib/auth/token.ts src/lib/auth/api.ts
                   src/lib/rpc.ts src/routes/+layout.ts src/routes/(app)/+layout.ts
                   src/routes/login/+page.ts src/routes/(app)/+page.svelte],
        do: assert(File.regular?(Path.join(web, file)), file)

    refute File.exists?(Path.join(web, "src/hooks.server.ts"))
    refute File.exists?(Path.join(web, "src/lib/server"))
    refute File.exists?(Path.join(web, "src/routes/logout"))
    assert File.read!(Path.join(web, "src/app.d.ts")) =~ "signOut?: 'incomplete'"
    assert File.read!(Path.join(web, "vite.config.ts")) =~ "fallback: 'index.html'"
    assert File.read!(Path.join(web, "src/routes/login/+page.svelte")) =~ "setToken(result.token)"
  end

  test "rodar de novo não sobrescreve o que o projeto mudou", %{web: web} do
    Web.run(["--path", web, "--ui", "tailwind"])
    page = Path.join(web, "src/routes/(app)/+page.svelte")
    File.write!(page, "meu painel\n")

    Web.run(["--path", web, "--ui", "tailwind"])
    assert File.read!(page) == "meu painel\n"
  end

  test "modo e base que ainda não existem falham com a lista", %{web: web} do
    assert_raise Mix.Error, ~r/Modos: bff, public/, fn ->
      Web.run(["--path", web, "--mode", "outro"])
    end

    assert_raise Mix.Error, ~r/Bases: tailwind, daisyui, shadcn/, fn ->
      Web.run(["--path", web, "--ui", "outra"])
    end
  end
end
