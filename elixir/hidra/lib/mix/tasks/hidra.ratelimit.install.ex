if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Ratelimit.Install do
    @shortdoc "Instala o módulo ratelimit: limite de chamadas por action, login protegido"
    @moduledoc """
    Instala o módulo `ratelimit` do Hidra: o `ash_rate_limiter` (Hammer por baixo) configurado e,
    com o accounts, as actions de autenticação limitadas.

        mix hidra.ratelimit.install --yes

    Gera e liga:

      * as dependências `ash_rate_limiter` e `hammer` (opcional nele), o formatter e `<App>.Hammer` (backend ETS) na árvore de
        supervisão, com `config :<app>, :ash_rate_limiter, hammer: <App>.Hammer`;
      * `Hidra.Plug.ClientIp` no endpoint, antes do router: o IP do cliente vai para o contexto do
        Ash, e o limite do login conta por email e IP (`Hidra.RateLimit.auth_key/2`);
      * com o accounts, a extensão `AshRateLimiter` no `User` e o bloco `rate_limit` com as actions
        de autenticação que existirem (login por senha 10/min, cadastro 5/min, pedido de troca de
        senha e de link mágico 3/min); a regra `ratelimit/auth-limited` cobra isso;
      * o `ApiAuth` gerado passa a responder 429 ("muitas tentativas") quando o limite estoura.

    Depois: `--rate-limit 30/min` no `hidra.gen.action` e no `hidra.gen.integration`. O backend
    ETS conta por servidor: com várias instâncias, troque pelo backend Redis do Hammer.
    """

    use Igniter.Mix.Task

    import Hidra.Gen.Install

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Application, Config, Deps, Formatter}
    alias Igniter.Project.Module, as: ProjectModule

    # Limite padrão de cada action de autenticação: {limite, minutos}.
    @auth_limits [
      sign_in_with_password: {10, 1},
      register_with_password: {5, 1},
      request_password_reset_token: {3, 1},
      request_magic_link: {3, 1}
    ]

    @old_failure ~s|do: json(conn, 401, %{error: "email ou senha inválidos"})|

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{group: :hidra, schema: [yes: :boolean], aliases: [y: :yes]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = Application.app_name(igniter)
      prefix = Gen.prefix(igniter)
      hammer = Module.concat(prefix, Hammer)

      igniter
      |> Deps.add_dep({:ash_rate_limiter, "~> 2.0"}, on_exists: :skip, yes?: true)
      # O Hammer é dependência opcional do ash_rate_limiter: o projeto declara.
      |> Deps.add_dep({:hammer, "~> 7.0"}, on_exists: :skip, yes?: true)
      |> Formatter.import_dep(:ash_rate_limiter)
      |> create_new(hammer, """
      @moduledoc \"\"\"
      Contador do limite de chamadas (`ash_rate_limiter`, Hammer com backend ETS). Conta por
      servidor: com várias instâncias, use o backend Redis do Hammer.
      \"\"\"
      use Hammer, backend: :ets
      """)
      |> Application.add_new_child(
        {hammer, {:code, quote(do: [clean_period: :timer.minutes(1)])}}
      )
      |> Config.configure_new("config.exs", app, [:ash_rate_limiter, :hammer], hammer)
      |> client_ip(Phoenix.web_module(igniter))
      |> auth_limits(Module.concat([prefix, Accounts, User]), hammer)
      |> api_auth_429(Phoenix.web_module(igniter))
      |> configure_modules([:ratelimit])
      |> Igniter.add_task("deps.get")
      |> Igniter.add_notice(
        "Hidra: limite operações caras com `--rate-limit 30/min` no `hidra.gen.action` e no " <>
          "`hidra.gen.integration`. O backend ETS conta por servidor."
      )
    end

    defp client_ip(igniter, web) do
      endpoint = Module.concat(web, Endpoint)
      source = module_source(igniter, endpoint)

      if source == "" or source =~ "Hidra.Plug.ClientIp",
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
          "\n\\2plug Hidra.Plug.ClientIp\\1",
          global: false
        )

      {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
    end

    defp auth_limits(igniter, user, hammer) do
      source = module_source(igniter, user)
      actions = Enum.filter(@auth_limits, fn {name, _} -> source =~ ":#{name}" end)

      cond do
        not (source =~ "AshAuthentication") or actions == [] -> igniter
        source =~ ~r/^\s*rate_limit\s+do\b/m -> igniter
        true -> add_limits(igniter, user, hammer, actions)
      end
    end

    defp add_limits(igniter, user, hammer, actions) do
      lines =
        Enum.map_join(actions, "\n", fn {name, {limit, minutes}} ->
          "action #{inspect(name)}, limit: #{limit}, per: :timer.minutes(#{minutes}), " <>
            "key: &Hidra.RateLimit.auth_key/2"
        end)

      igniter
      |> Spark.Igniter.add_extension(user, Ash.Resource, :extensions, AshRateLimiter)
      |> Ash.Resource.Igniter.add_block(user, :rate_limit, """
      backend #{inspect(hammer)}
      #{lines}
      """)
    end

    # O `ApiAuth` gerado pelo accounts respondia 401 para toda falha; limite estourado é 429.
    defp api_auth_429(igniter, web) do
      api_auth = Module.concat(web, ApiAuth)
      source = module_source(igniter, api_auth)

      if source =~ @old_failure,
        do:
          Igniter.update_elixir_file(
            igniter,
            ProjectModule.proper_location(igniter, api_auth),
            &replace_failure/1
          ),
        else: igniter
    end

    defp replace_failure(zipper) do
      text = zipper |> Sourceror.Zipper.topmost_root() |> Sourceror.to_string()

      new =
        text
        |> String.replace(
          "def handle_failure(conn, _activity, _reason),",
          "def handle_failure(conn, _activity, reason) do"
        )
        |> String.replace(@old_failure, """
        if Hidra.RateLimit.limited?(reason),
          do: json(conn, 429, %{error: "muitas tentativas; tente de novo em instantes"}),
          else: json(conn, 401, %{error: "email ou senha inválidos"})
        end
        """)

      {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
    end
  end
end
