defmodule Mix.Tasks.Hidra.New do
  @shortdoc "Cria um projeto Hidra (monorepo com api/)"

  @moduledoc """
  Cria um projeto Hidra: monorepo com o backend Phoenix, Ash e Hidra em `api/`.

      mix hidra.new meu_app
      mix hidra.new meu_app --realms backoffice,product --auth password,google --db-port 5433
      mix hidra.new meu_app --no-setup            # sem subir o Postgres nem rodar o check
      mix hidra.new loja    --with accounts,rbac,admin,audit
      mix hidra.new servico --with accounts,api --front-mode none   # só API, em api/
      mix hidra.new servico --layout single --with accounts,api     # só API, Phoenix na raiz
      mix hidra.new app --front-mode public --ui daisyui   # front estático, token no cliente
      mix hidra.new --questions                   # o que perguntar antes, em JSON

  Faz, sem perguntas: a raiz (`AGENTS.md`, `README.md`, `docs/`, `docker-compose.yml`); o
  `api/` pelo `igniter.new` com `phx.new` e as dependências do Ash; o `hidra.install` (contas,
  perfis de acesso, permissões, admin LiveView, Boundary); a migração inicial; o repositório git.
  Com setup (padrão), sobe o Postgres pelo `docker compose`, roda `mix ash.setup`, o seed
  (`priv/repo/seeds.exs`: papéis do sistema e, com rbac, a conta de dono de dev) e o
  `mix hidra.check`.

  `--with` escolhe os módulos (ADR 0021): `accounts`, `rbac` (traz accounts), `admin` (traz
  accounts e rbac), `api`, `audit`, `tenant`, `typescript`, `ratelimit` (limite de chamadas; com
  accounts, o login nasce limitado), `storage` (arquivos anexados pelo ash_storage). Padrão: accounts, rbac, admin, api, audit. Cada
  módulo instala só as dependências dele.

  `--questions` imprime o catálogo de perguntas (`HidraNew.Questions`): com um pedido genérico,
  pergunte ao usuário, monte o `--with`, o `--realms` e o `--auth` pelas respostas e rode os
  comandos de `after` depois.

  Opções: `--app` (nome OTP; padrão, o nome do diretório), `--realms` (padrão
  `backoffice,product`), `--auth` (padrão `password`), `--db-port` (padrão 5432), `--hidra-path`
  (usa um checkout local do Hidra em vez do GitHub), `--no-setup`.

  Front (ADR 0025): com `accounts` e `api` (ou `typescript`), gera o `web/` SvelteKit pelo
  `mix hidra.gen.web` (precisa do Bun). `--front-mode bff` (padrão: o servidor do SvelteKit fala com
  a API, token em cookie httpOnly), `public` (app estático, token no cliente, pronto para o
  Capacitor) ou `none`. `--ui shadcn|daisyui|tailwind` (padrão: shadcn no `bff`, tailwind no
  `public`).

  `--layout monorepo|single` (ADR 0026): `monorepo` (padrão) põe o Phoenix em `api/`, ao lado do
  `web/`; `single` põe o Phoenix na raiz do projeto, com `AGENTS.md`, `docs/` e
  `docker-compose.yml` junto do `mix.exs` e, se pedido, o front em `web/` dentro dele. No
  `single`, o padrão do `--front-mode` é `none`.

  Termina com uma linha JSON: `{"ok":true,"path":...,"steps":[...],"next":[...]}` ou, no erro,
  `{"ok":false,"step":...,"output":...}` e status 1.
  """

  use Mix.Task

  @switches [
    app: :string,
    realms: :string,
    auth: :string,
    db_port: :integer,
    hidra_path: :string,
    with: :string,
    setup: :boolean,
    front_mode: :string,
    ui: :string,
    layout: :string,
    questions: :boolean
  ]

  @impl Mix.Task
  def run(argv) do
    if "--questions" in argv,
      do: Mix.shell().info(json(%{questions: HidraNew.Questions.list()})),
      else: create(argv)
  end

  defp create(argv) do
    case OptionParser.parse(argv, strict: @switches) do
      {parsed, [name], []} ->
        name |> HidraNew.options(parsed) |> HidraNew.run() |> report()

      {_parsed, _args, [{flag, _} | _]} ->
        fail("opção desconhecida: #{flag}", "use mix help hidra.new")

      _ ->
        fail("informe o nome do projeto", "mix hidra.new meu_app")
    end
  end

  defp report({:ok, summary}), do: Mix.shell().info(json(summary))

  defp report({:error, step, output}) do
    Mix.shell().error(json(%{ok: false, step: step, output: output}))
    exit({:shutdown, 1})
  end

  defp fail(message, fix) do
    Mix.shell().error(json(%{ok: false, step: "argumentos", output: message, fix: fix}))
    exit({:shutdown, 1})
  end

  # O archive não tem dependências: JSON pelo módulo nativo do Elixir 1.18.
  defp json(term), do: JSON.encode!(term)
end
