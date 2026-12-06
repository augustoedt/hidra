if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Install do
    @shortdoc "Instala o Hidra e os módulos escolhidos num projeto Phoenix/Ash"

    @moduledoc """
    Instala o núcleo do Hidra e os módulos escolhidos (ADR 0021):

        mix hidra.install --with accounts,rbac,admin --realms backoffice,product --auth password --yes
        mix hidra.install --dry-run                  # mostra o diff sem gravar

    O núcleo configura o formatter, o Credo (`Hidra.Credo`) e o Ash, liga o Boundary e grava
    `config :hidra, modules`. Cada módulo tem o próprio instalador, que esta task chama na ordem
    das dependências: `hidra.accounts.install` (pacote `hidra_accounts`), `hidra.rbac.install`
    (`hidra_rbac`) e `hidra.admin.install` (`hidra_admin`). Módulo pedido cujo pacote não está nas
    dependências vira erro com a linha para o `mix.exs`. `api` e `audit` estão no próprio `hidra`.

    ## Opções

      * `--with` — módulos (`accounts`, `rbac`, `admin`, `api`, `audit`). Sem a opção: os já
        declarados em `config :hidra, modules`; num projeto novo, accounts e rbac, mais admin, api e
        audit quando o projeto já tem o que eles precisam.
      * `--realms` e `--auth` — repassadas ao `hidra.accounts.install`.
      * `--yes` e `--dry-run` — do Igniter.

    Rodar de novo não duplica nada.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Hidra.Gen.Install
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Config, Deps, Formatter}
    alias Igniter.Project.Module, as: ProjectModule

    # Instalador e pacote de cada módulo com pacote próprio, na ordem das dependências.
    @installers [
      accounts: {"hidra.accounts.install", Mix.Tasks.Hidra.Accounts.Install, :hidra_accounts},
      rbac: {"hidra.rbac.install", Mix.Tasks.Hidra.Rbac.Install, :hidra_rbac},
      admin: {"hidra.admin.install", Mix.Tasks.Hidra.Admin.Install, :hidra_admin},
      tenant: {"hidra.tenant.install", Mix.Tasks.Hidra.Tenant.Install, :hidra_tenant},
      typescript: {"hidra.typescript.install", Mix.Tasks.Hidra.Typescript.Install, :hidra},
      ratelimit: {"hidra.ratelimit.install", Mix.Tasks.Hidra.Ratelimit.Install, :hidra},
      storage: {"hidra.storage.install", Mix.Tasks.Hidra.Storage.Install, :hidra}
    ]

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [realms: :csv, auth: :csv, with: :csv, yes: :boolean],
        composes: [
          "hidra.accounts.install",
          "hidra.rbac.install",
          "hidra.admin.install",
          "hidra.boundary.install"
        ],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      with {:ok, modules, explicit?} <- modules(igniter),
           :ok <- check_auth(option(igniter, :auth, ["password"])) do
        install(igniter, modules, explicit?)
      else
        {:error, message} -> Igniter.add_issue(igniter, message)
      end
    end

    @supported_auth ~w(password google)

    # Conferido antes de chamar qualquer instalador, para o erro sair um só (ADR 0017).
    defp check_auth(auth) do
      case Enum.reject(auth, &(&1 in @supported_auth)) do
        [] ->
          :ok

        ["apple" | _] ->
          {:error,
           "--auth apple é recusado: o AshAuthentication 4.15.1 prende o assent na 0.2.13, com o " <>
             "CVE crítico EEF-CVE-2026-117656 no login com Apple. Use password ou google (ADR 0017)."}

        other ->
          {:error,
           "--auth não suporta #{Enum.join(other, ", ")}. Use #{Enum.join(@supported_auth, ", ")}."}
      end
    end

    defp install(igniter, modules, explicit?) do
      igniter
      |> configure_core()
      |> cors(modules)
      |> then(
        &Enum.reduce(@installers, &1, fn {name, installer}, igniter ->
          if name in modules,
            do: run_installer(igniter, name, installer, modules, explicit?),
            else: igniter
        end)
      )
      |> Igniter.compose_task("hidra.boundary.install", [])
      |> Install.configure_modules(modules)
      |> Igniter.add_notice("""
      Hidra: módulos #{Enum.map_join(modules -- [:core], ", ", &to_string/1)} instalados. Próximos passos:
        1. mix ash.codegen add_hidra_accounts && mix ash.migrate
        2. #{if :rbac in modules, do: "<App>.Access.Seeds.run() (perfis de acesso do sistema)", else: "crie as contas pelo fluxo de autenticação"}
        3. mix hidra.check --format json
           O Boundary já foi ligado (hidra.boundary.install): rode `mix deps.get` se o boundary
           acabou de entrar no mix.exs.
      """)
    end

    defp run_installer(igniter, name, {task, module, package}, modules, explicit?) do
      cond do
        not Code.ensure_loaded?(module) ->
          Igniter.add_issue(
            igniter,
            "O módulo #{name} precisa do pacote #{package}: acrescente " <>
              "`{:#{package}, github: \"augustoedt/hidra\", sparse: \"elixir/#{package}\"}` ao mix.exs."
          )

        name == :admin ->
          admin(igniter, task, explicit?)

        true ->
          Igniter.compose_task(igniter, task, installer_args(igniter, name, modules))
      end
    end

    defp installer_args(igniter, :accounts, modules) do
      Enum.flat_map([:realms, :auth], fn key ->
        case igniter.args.options[key] do
          value when value in [nil, []] -> []
          value -> ["--#{key}", Enum.join(value, ",")]
        end
      end) ++
        if(:rbac in modules, do: ["--rbac"], else: []) ++
        if(:api in modules or :typescript in modules, do: ["--api"], else: [])
    end

    defp installer_args(igniter, :rbac, _modules) do
      realms = igniter.args.options[:realms]
      auth = igniter.args.options[:auth]

      if(realms in [nil, []], do: [], else: ["--realms", Enum.join(realms, ",")]) ++
        if(auth in [nil, []] or "password" in auth, do: [], else: ["--no-password"])
    end

    defp installer_args(_igniter, _name, _modules), do: []

    # Pedido com `--with admin`, a falta do AshAuthentication.Phoenix é erro; sem `--with`, aviso.
    defp admin(igniter, task, explicit?) do
      live_user_auth = Phoenix.web_module_name(igniter, "LiveUserAuth")

      message =
        "o admin LiveView precisa de #{inspect(live_user_auth)}. Rode " <>
          "`mix igniter.install ash_authentication_phoenix` e depois `mix hidra.admin.install --yes`."

      case ProjectModule.module_exists(igniter, live_user_auth) do
        {true, igniter} -> Igniter.compose_task(igniter, task, [])
        {false, igniter} when explicit? -> Igniter.add_issue(igniter, "Hidra: " <> message)
        {false, igniter} -> Igniter.add_notice(igniter, "Hidra: " <> message)
      end
    end

    # `--with accounts,rbac,admin` (ADR 0021). Sem a opção: contas e RBAC, mais admin, api e
    # audit quando o projeto já tem o que eles precisam (o comportamento de antes da opção).
    defp modules(igniter) do
      case option(igniter, :with, nil) do
        nil ->
          {:ok, declared_modules(igniter) || default_modules(igniter), false}

        names ->
          case names |> Enum.map(&String.to_atom/1) |> Hidra.Modules.resolve() do
            {:ok, modules} ->
              {:ok, modules, true}

            {:error, unknown} ->
              {:error, unknown_message(unknown)}
          end
      end
    end

    # Projeto que já declara `config :hidra, modules` reinstala o que declarou: rodar de novo sem
    # `--with` não acrescenta módulo por ter achado uma dependência nova.
    # Módulo conhecido do Hidra cujo pacote não está no projeto: diz qual pacote acrescentar.
    defp unknown_message(unknown) do
      packages =
        for {name, {_task, _module, package}} <- @installers, into: %{}, do: {name, package}

      case Enum.split_with(unknown, &Map.has_key?(packages, &1)) do
        {[name | _], _} ->
          package = packages[name]

          "O módulo #{name} é do pacote #{package}, que não está no projeto: acrescente " <>
            "`{:#{package}, github: \"augustoedt/hidra\", sparse: \"elixir/#{package}\"}` ao mix.exs."

        {[], unknown} ->
          "--with não conhece #{Enum.map_join(unknown, ", ", &to_string/1)}. Módulos: " <>
            Enum.map_join(
              Map.keys(packages) ++ (Hidra.Modules.names() -- [:core]),
              ", ",
              &to_string/1
            ) <>
            "."
      end
    end

    defp declared_modules(igniter), do: Gen.declared_modules(igniter)

    defp default_modules(igniter) do
      {admin?, _igniter} =
        ProjectModule.module_exists(igniter, Phoenix.web_module_name(igniter, "LiveUserAuth"))

      # Só módulos cujo pacote está carregado (ADR 0021): projeto só com `hidra` fica no núcleo.
      available = Hidra.Modules.names()

      ([:core, :accounts, :rbac] ++
         if(admin?, do: [:admin], else: []) ++
         if(Deps.has_dep?(igniter, :ash_json_api), do: [:api], else: []) ++
         if(Deps.has_dep?(igniter, :ash_paper_trail), do: [:audit], else: []))
      |> Enum.filter(&(&1 in available))
    end

    defp option(igniter, key, default) do
      case igniter.args.options[key] do
        value when value in [nil, []] -> default
        value -> value
      end
    end

    # Núcleo: formatter, Credo e as configs do Ash que valem para qualquer projeto.
    defp configure_core(igniter) do
      igniter
      |> Config.configure_new(
        "config.exs",
        :ash,
        [:default_string_length_count],
        :codepoints
      )
      # Senha e token não aparecem em mensagens de erro (guia Backwards Compatibility Config).
      |> Config.configure_new("config.exs", :ash, [:redact_sensitive_values_in_errors?], true)
      |> Formatter.import_dep(:hidra)
      |> credo_config()
    end

    # CORS para o front no modo `public` (ADR 0025): o plug entra antes do router, e as origens
    # ficam vazias (nada liberado) até o projeto declarar as do app.
    defp cors(igniter, modules) do
      if Enum.any?([:api, :typescript], &(&1 in modules)) do
        igniter
        |> Config.configure_new("config.exs", :hidra, [:cors_origins], [])
        |> cors_plug(Phoenix.web_module_name(igniter, "Endpoint"))
      else
        igniter
      end
    end

    defp cors_plug(igniter, endpoint) do
      source = Install.module_source(igniter, endpoint)

      if source == "" or source =~ "Hidra.Plug.Cors",
        do: igniter,
        else:
          Igniter.update_elixir_file(
            igniter,
            ProjectModule.proper_location(igniter, endpoint),
            &before_router/1
          )
    end

    defp before_router(zipper) do
      text = zipper |> Sourceror.Zipper.topmost_root() |> Sourceror.to_string()

      new =
        Regex.replace(
          ~r/(\n(\s*)plug [A-Z][\w.]*\.Router\n)/,
          text,
          "\n\\2plug Hidra.Plug.Cors\\1",
          global: false
        )

      {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
    end

    defp credo_config(igniter) do
      cond do
        not Igniter.exists?(igniter, ".credo.exs") ->
          Igniter.create_new_file(
            igniter,
            ".credo.exs",
            ~s|%{configs: [%{name: "default", plugins: [{Hidra.Credo, []}]}]}\n|
          )

        module_file_contains?(igniter, ".credo.exs", "Hidra.Credo") ->
          igniter

        true ->
          Igniter.add_notice(
            igniter,
            "Hidra: acrescente {Hidra.Credo, []} aos plugins do .credo.exs."
          )
      end
    end

    # O arquivo pode não estar aberto nesta execução do Igniter: cai para o disco.
    defp module_file_contains?(igniter, path, text) do
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> String.contains?(Rewrite.Source.get(source, :content), text)
        _ -> File.regular?(path) and String.contains?(File.read!(path), text)
      end
    end
  end
end
