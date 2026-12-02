if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Typescript.Install do
    @shortdoc "Instala o módulo typescript: o cliente TypeScript pelo ash_typescript (RPC e Channels)"

    @moduledoc """
    Instala o módulo `typescript` do Hidra (ADR 0024): o `ash_typescript` configurado do jeito do
    Hidra, sem o instalador dele.

        mix hidra.typescript.install --yes

    Gera e liga:

      * a dependência `ash_typescript` e a config (`priv/typescript/` como saída, Zod, funções de
        validação e as versões por Channel);
      * o manifest (`<App>.AshTypescriptManifest`);
      * `POST /rpc/run` e `POST /rpc/validate` no pipeline `:api` (o do token), pelo
        `<Web>.RpcController`, que chama o `Hidra.Rpc` (descarta o tenant mandado pelo cliente);
      * o socket `/socket` (`<Web>.UserSocket`), autenticado pelo token do login com a mesma
        validação do HTTP (`Hidra.Account.Token`), e o canal `"rpc:*"` (`<Web>.RpcChannel`).

    Depois: expor resources com `mix hidra.gen.resource ... --rpc` e gerar o TypeScript com
    `mix ash_typescript.codegen`. O front precisa de `zod`, `phoenix` e `@types/phoenix`.
    """

    use Igniter.Mix.Task

    import Hidra.Gen.Install

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Application, Config, Deps}

    @config [
      output_file: "priv/typescript/ash_rpc.ts",
      run_endpoint: "/rpc/run",
      validate_endpoint: "/rpc/validate",
      input_field_formatter: :camel_case,
      output_field_formatter: :camel_case,
      generate_zod_schemas: true,
      generate_validation_functions: true,
      generate_phx_channel_rpc_actions: true,
      phoenix_import_path: "phoenix"
    ]

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{group: :hidra, schema: [yes: :boolean], aliases: [y: :yes]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = Application.app_name(igniter)
      prefix = Gen.prefix(igniter)
      web = Phoenix.web_module(igniter)
      manifest = Module.concat(prefix, AshTypescriptManifest)

      igniter
      |> Deps.add_dep({:ash_typescript, "~> 0.19.3"}, on_exists: :skip, yes?: true)
      |> Igniter.add_task("deps.get")
      |> Config.configure_new("config.exs", :ash_typescript, [:manifest], manifest)
      |> then(fn igniter ->
        Enum.reduce(@config, igniter, fn {key, value}, igniter ->
          Config.configure_new(igniter, "config.exs", :ash_typescript, [key], value)
        end)
      end)
      |> create_new(manifest, """
      @moduledoc "Manifest do ash_typescript: as actions expostas no RPC (gerado pelo Hidra)."
      use AshTypescript.Manifest, otp_app: #{inspect(app)}
      """)
      |> create_new(Module.concat(web, RpcController), controller(web, app))
      |> create_new(Module.concat(web, RpcChannel), channel(app))
      |> create_new(Module.concat(web, UserSocket), socket(igniter, web, app, prefix))
      |> wire_router(web)
      |> wire_endpoint(web)
      |> configure_modules([:typescript])
      |> Igniter.add_notice(
        "Hidra: exponha resources com `mix hidra.gen.resource ... --rpc` e gere o TypeScript com " <>
          "`mix ash_typescript.codegen` (priv/typescript/). O front precisa de zod, phoenix e @types/phoenix."
      )
    end

    defp controller(web, app) do
      """
      @moduledoc \"\"\"
      RPC do ash_typescript pelo HTTP (`POST /rpc/run`, `POST /rpc/validate`), no pipeline `:api`
      (token). Passa pelo `Hidra.Rpc`, que descarta o tenant mandado pelo cliente (ADR 0024).
      \"\"\"
      use #{inspect(web)}, :controller

      def run(conn, params), do: json(conn, Hidra.Rpc.run(#{inspect(app)}, conn, params))

      def validate(conn, params), do: json(conn, Hidra.Rpc.validate(#{inspect(app)}, conn, params))
      """
    end

    defp channel(app) do
      """
      @moduledoc "RPC do ash_typescript pelo Channel (as funções `...Channel` geradas), com o ator do socket."
      use Phoenix.Channel

      @impl true
      def join("rpc:" <> _topic, _payload, socket), do: {:ok, socket}

      @impl true
      def handle_in("run", params, socket),
        do: {:reply, {:ok, Hidra.Rpc.run(#{inspect(app)}, socket, params)}, socket}

      def handle_in("validate", params, socket),
        do: {:reply, {:ok, Hidra.Rpc.validate(#{inspect(app)}, socket, params)}, socket}
      """
    end

    # Com o accounts, o socket só abre com um token válido do login (o mesmo do Bearer); com o rbac,
    # a conta vem com o papel e suspensa não entra. Sem o accounts, o socket não tem ator.
    defp socket(igniter, web, app, prefix) do
      user = Module.concat([prefix, Accounts, User])
      accounts? = Gen.source(igniter, user) =~ "Hidra.Dsl.Account"
      rbac? = Gen.source(igniter, Module.concat([prefix, Access, Role])) != ""

      connect =
        cond do
          accounts? and rbac? ->
            """
            alias Hidra.Access.{Session, Tenant}
            alias Hidra.Account.Token

            @impl true
            def connect(%{"token" => token}, socket, _connect_info) do
              with {:ok, user} <- Token.user(#{inspect(app)}, token),
                   %{} = user <- Session.active_user(user) do
                {:ok, socket |> assign(:ash_actor, user) |> assign(:ash_tenant, Tenant.of(user))}
              else
                _ -> :error
              end
            end

            def connect(_params, _socket, _connect_info), do: :error
            """

          accounts? ->
            """
            alias Hidra.Account.Token

            @impl true
            def connect(%{"token" => token}, socket, _connect_info) do
              case Token.user(#{inspect(app)}, token) do
                {:ok, user} -> {:ok, socket |> assign(:ash_actor, user) |> assign(:ash_tenant, Map.get(user, :tenant_id))}
                :error -> :error
              end
            end

            def connect(_params, _socket, _connect_info), do: :error
            """

          true ->
            """
            @impl true
            def connect(_params, socket, _connect_info), do: {:ok, socket}
            """
        end

      """
      @moduledoc \"\"\"
      Socket do cliente TypeScript (`/socket`): `new Socket("/socket", {params: {token}})`, com o token
      do login da API. Guarda `ash_actor` e `ash_tenant`, que o RPC pelo Channel usa (ADR 0024).
      \"\"\"
      use Phoenix.Socket

      channel "rpc:*", #{inspect(Module.concat(web, RpcChannel))}

      #{connect}
      @impl true
      def id(_socket), do: nil
      """
    end

    defp wire_router(igniter, web) do
      case Phoenix.list_routers(igniter) do
        {igniter, [router]} ->
          if module_source(igniter, router) =~ "RpcController",
            do: igniter,
            else:
              Phoenix.add_scope(
                igniter,
                "/rpc",
                "pipe_through [:api]\npost \"/run\", RpcController, :run\npost \"/validate\", RpcController, :validate\n",
                router: router,
                arg2: web
              )

        {igniter, _routers} ->
          Igniter.add_notice(
            igniter,
            "Hidra: acrescente ao router, no pipeline :api, `post \"/rpc/run\", RpcController, :run` e `post \"/rpc/validate\", RpcController, :validate`."
          )
      end
    end

    defp wire_endpoint(igniter, web) do
      endpoint = Module.concat(web, Endpoint)
      source = module_source(igniter, endpoint)

      cond do
        source == "" ->
          igniter

        source =~ "UserSocket" ->
          igniter

        true ->
          igniter
          |> Igniter.update_elixir_file(
            Igniter.Project.Module.proper_location(igniter, endpoint),
            &add_socket(&1, web)
          )
      end
    end

    # O socket entra antes do `socket "/live"` ou, sem ele, logo depois do `use Phoenix.Endpoint`.
    defp add_socket(zipper, web) do
      line =
        "  socket \"/socket\", #{inspect(Module.concat(web, UserSocket))}, websocket: true, longpoll: false\n\n"

      text = zipper |> Sourceror.Zipper.topmost_root() |> Sourceror.to_string()

      new =
        if text =~ ~s(socket "/live"),
          do: Regex.replace(~r/(  socket "\/live")/, text, line <> "\\1", global: false),
          else:
            Regex.replace(~r/(use Phoenix\.Endpoint[^\n]*\n)/, text, "\\1\n" <> line,
              global: false
            )

      {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
    end
  end
end
