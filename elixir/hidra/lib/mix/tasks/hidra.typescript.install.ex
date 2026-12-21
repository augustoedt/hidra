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
      |> create_new(Module.concat(web, RpcChannel), channel(igniter, app, prefix))
      |> create_new(Module.concat(web, UserSocket), socket(igniter, web, app, prefix))
      |> wire_router(web)
      |> wire_endpoint(web)
      |> socket_test(web, app, prefix)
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

    # Com o accounts, o Channel confere a sessão no `join` e a cada comando
    # (`Hidra.Account.SocketSession.revalidate/1`): logout, token vencido, conta suspensa ou papel
    # trocado valem já no comando seguinte, e sessão inválida encerra o canal.
    defp channel(igniter, app, prefix) do
      if accounts?(igniter, prefix) do
        """
        @moduledoc \"\"\"
        RPC do ash_typescript pelo Channel (as funções `...Channel` geradas), com o ator do socket.
        A sessão é conferida no `join` e a cada comando: token vencido ou revogado, ou conta
        suspensa, encerra o canal com `session_expired`, e o cliente refaz o login. Sem conseguir
        conferir (banco fora), o comando é recusado com `session_unavailable` e o canal fica aberto.
        \"\"\"
        use Phoenix.Channel

        alias Hidra.Account.SocketSession

        @impl true
        def join("rpc:" <> _topic, _payload, socket) do
          case SocketSession.revalidate(socket) do
            {:ok, socket} -> {:ok, socket}
            {:error, reason} -> {:error, %{reason: Atom.to_string(reason)}}
          end
        end

        @impl true
        def handle_in(event, params, socket) when event in ["run", "validate"] do
          case SocketSession.revalidate(socket) do
            {:ok, socket} ->
              {:reply, {:ok, rpc(event, params, socket)}, socket}

            {:error, :session_unavailable} ->
              {:reply, {:error, %{reason: "session_unavailable"}}, socket}

            {:error, :session_expired} ->
              {:stop, {:shutdown, :session_expired}, {:error, %{reason: "session_expired"}}, socket}
          end
        end

        defp rpc("run", params, socket), do: Hidra.Rpc.run(#{inspect(app)}, socket, params)
        defp rpc("validate", params, socket), do: Hidra.Rpc.validate(#{inspect(app)}, socket, params)
        """
      else
        """
        @moduledoc "RPC do ash_typescript pelo Channel (as funções `...Channel` geradas), sem login."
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
    end

    defp accounts?(igniter, prefix),
      do: Gen.source(igniter, Module.concat([prefix, Accounts, User])) =~ "Hidra.Dsl.Account"

    # Com o accounts, o socket só abre com um token válido do login (o mesmo do Bearer); com o rbac,
    # a conta vem com o papel e suspensa não entra. Sem o accounts, o socket não tem ator.
    defp socket(igniter, web, app, prefix) do
      accounts? = accounts?(igniter, prefix)
      rbac? = Gen.source(igniter, Module.concat([prefix, Access, Role])) != ""

      # Com o accounts, o id é a sessão (`"socket_session:<jti>"`): o logout fecha o socket na hora.
      id =
        if accounts?,
          do: "@impl true\ndef id(socket), do: SocketSession.id(socket)\n",
          else: "@impl true\ndef id(_socket), do: nil\n"

      connect =
        cond do
          accounts? and rbac? ->
            """
            alias Hidra.Access.{Session, Tenant}
            alias Hidra.Account.SocketSession

            # Valida o token como o HTTP e guarda só a identificação da sessão (nunca o token); o
            # RpcChannel a confere a cada comando (SocketSession.revalidate/1).
            @impl true
            def connect(%{"token" => token}, socket, _connect_info) do
              SocketSession.connect(socket, #{inspect(app)}, token,
                load: &Session.load_active/1,
                tenant: &Tenant.of/1
              )
            end

            def connect(_params, _socket, _connect_info), do: :error
            """

          accounts? ->
            """
            alias Hidra.Account.SocketSession

            # Valida o token como o HTTP e guarda só a identificação da sessão (nunca o token); o
            # RpcChannel a confere a cada comando (SocketSession.revalidate/1).
            @impl true
            def connect(%{"token" => token}, socket, _connect_info),
              do: SocketSession.connect(socket, #{inspect(app)}, token)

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
      #{id}
      """
    end

    # Teste do socket gerado (ADR 0024, "Como verificar"): token válido conecta com a conta; token
    # inválido, ausente ou revogado no logout é recusado; com o canal aberto, logout, vencimento e
    # suspensão valem no comando seguinte, e o socket não guarda o token. Só com login por senha (o
    # teste entra pela estratégia de senha para obter um token de verdade).
    # Com o rbac: o papel trocado com o canal aberto vale no comando seguinte (as permissões do
    # ator vêm do papel relido, não do guardado na conexão).
    defp role_test(igniter, prefix) do
      role = Module.concat([prefix, Access, Role])

      if Gen.source(igniter, role) == "" do
        ""
      else
        permission = Module.concat([prefix, Access, Permission])

        """
        test "papel trocado com o canal aberto vale no comando seguinte" do
            alias Hidra.Access
            alias #{inspect(permission)}
            alias #{inspect(role)}

            {user, token} = signed_in()
            [permission | _] = Permission.values()
            n = System.unique_integer([:positive])

            sem = Ash.Seed.seed!(Role, %{key: "socket_sem_\#{n}", realm: :backoffice, permissions: []})
            com = Ash.Seed.seed!(Role, %{key: "socket_com_\#{n}", realm: :backoffice, permissions: [permission]})

            Ash.Seed.update!(user, %{role_id: sem.id})
            {:ok, socket} = socket_for(%{"token" => token})
            refute Access.can?(socket.assigns.ash_actor, permission)

            Ash.Seed.update!(user, %{role_id: com.id})
            assert {:ok, socket} = SocketSession.revalidate(socket)
            assert socket.assigns.ash_actor.role.id == com.id
            assert Access.can?(socket.assigns.ash_actor, permission)
          end
        """
      end
    end

    defp socket_test(igniter, web, app, prefix) do
      user = Module.concat([prefix, Accounts, User])

      if Gen.source(igniter, user) =~ "hashed_password" do
        {use_case, igniter} = Gen.use_case(igniter)
        role_test = role_test(igniter, prefix)

        Igniter.create_new_file(
          igniter,
          "test/#{app}_web/user_socket_test.exs",
          """
          defmodule #{inspect(Module.concat(web, UserSocketTest))} do
            @moduledoc false
            #{use_case}

            import Phoenix.ChannelTest

            alias AshAuthentication.{BcryptProvider, Info, Strategy}
            alias AshAuthentication.TokenResource.Actions
            alias Hidra.Account.SocketSession
            alias #{inspect(Module.concat([prefix, Accounts, Token]))}
            alias #{inspect(user)}
            alias #{inspect(Module.concat(web, RpcChannel))}
            alias #{inspect(Module.concat(web, UserSocket))}

            @endpoint #{inspect(Module.concat(web, Endpoint))}
            @password "senha-de-teste-123"

            # Conta da equipe criada direto e o token de um login de verdade (estratégia de senha).
            defp signed_in do
              email = "socket\#{System.unique_integer([:positive])}@x.com"
              {:ok, hashed} = BcryptProvider.hash(@password)
              Ash.Seed.seed!(User, %{email: email, hashed_password: hashed, realm: :backoffice})

              {:ok, user} =
                User
                |> Info.strategy!(:password)
                |> Strategy.action(:sign_in, %{"email" => email, "password" => @password})

              {user, user.__metadata__.token}
            end

            defp socket_for(params), do: UserSocket.connect(params, %Phoenix.Socket{}, %{})

            # Canal do RPC aberto com a sessão do login.
            defp joined(token) do
              {:ok, socket} = connect(UserSocket, %{"token" => token})
              {:ok, _reply, socket} = subscribe_and_join(socket, RpcChannel, "rpc:teste")
              socket
            end

            test "token válido conecta com a conta" do
              {user, token} = signed_in()
              assert {:ok, socket} = socket_for(%{"token" => token})
              assert socket.assigns.ash_actor.id == user.id
            end

            test "token inválido ou ausente é recusado" do
              assert :error = socket_for(%{"token" => "token-invalido"})
              assert :error = socket_for(%{})
            end

            test "token revogado (logout) é recusado" do
              {_user, token} = signed_in()
              assert :ok = Actions.revoke(Token, token)
              assert :error = socket_for(%{"token" => token})
            end

            test "o socket guarda a sessão, nunca o token" do
              {_user, token} = signed_in()
              {:ok, socket} = socket_for(%{"token" => token})

              refute inspect(socket.assigns, limit: :infinity, printable_limit: :infinity) =~ token
              assert %{jti: jti, exp: _exp} = SocketSession.session(socket)
              assert UserSocket.id(socket) == SocketSession.topic(jti)
            end

            test "logout com o canal aberto: o comando seguinte é recusado e o canal fecha" do
              Process.flag(:trap_exit, true)
              {_user, token} = signed_in()
              socket = joined(token)

              ref = push(socket, "validate", %{})
              assert_reply ref, :ok

              assert :ok = Actions.revoke(Token, token)
              ref = push(socket, "run", %{})
              assert_reply ref, :error, %{reason: "session_expired"}
              assert_receive {:EXIT, _pid, {:shutdown, :session_expired}}
            end

            test "depois do logout, entrar de novo no canal é recusado" do
              {_user, token} = signed_in()
              {:ok, socket} = connect(UserSocket, %{"token" => token})

              assert :ok = Actions.revoke(Token, token)

              assert {:error, %{reason: "session_expired"}} =
                       subscribe_and_join(socket, RpcChannel, "rpc:teste")
            end

            test "sem conseguir conferir a sessão: session_unavailable, o canal fica aberto e volta a valer" do
              {_user, token} = signed_in()
              {:ok, socket} = connect(UserSocket, %{"token" => token})
              session = SocketSession.session(socket)

              # O join passa; a conferência seguinte não consegue ler (erro devolvido, como banco
              # fora, e não exceção); depois o banco volta.
              calls = :counters.new(1, [])

              flaky = fn user ->
                :counters.add(calls, 1, 1)

                case :counters.get(calls, 1) do
                  2 -> {:error, :unavailable}
                  _ -> session.load.(user)
                end
              end

              socket = %{socket | assigns: Map.put(socket.assigns, :hidra_session, %{session | load: flaky})}
              {:ok, _reply, socket} = subscribe_and_join(socket, RpcChannel, "rpc:teste")

              ref = push(socket, "run", %{})
              assert_reply ref, :error, %{reason: "session_unavailable"}
              assert Process.alive?(socket.channel_pid)

              ref = push(socket, "validate", %{})
              assert_reply ref, :ok
            end

            test "token vencido depois de conectar é recusado" do
              {_user, token} = signed_in()
              {:ok, socket} = socket_for(%{"token" => token})
              session = SocketSession.session(socket)
              past = %{session | exp: System.system_time(:second) - 1}

              assert {:error, :session_expired} =
                       SocketSession.revalidate(%{
                         socket
                         | assigns: Map.put(socket.assigns, :hidra_session, past)
                       })
            end

            test "conta suspensa depois de conectar é recusada" do
              {user, token} = signed_in()
              {:ok, socket} = socket_for(%{"token" => token})

              Ash.Seed.update!(user, %{status: :suspended})
              assert {:error, :session_expired} = SocketSession.revalidate(socket)
            end

            test "a conta é relida a cada comando" do
              {user, token} = signed_in()
              {:ok, socket} = socket_for(%{"token" => token})
              novo = "relida\#{System.unique_integer([:positive])}@x.com"

              Ash.Seed.update!(user, %{email: novo})
              assert {:ok, socket} = SocketSession.revalidate(socket)
              assert to_string(socket.assigns.ash_actor.email) == novo
            end
            #{role_test}
          end
          """,
          on_exists: :skip
        )
      else
        igniter
      end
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
