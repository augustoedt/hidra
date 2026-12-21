defmodule Hidra.Integration.HidraTenantAccountsTest do
  @moduledoc """
  `mix hidra.install --with accounts,rbac,tenant` num projeto Mix de verdade (etapa 5, parte 2):
  contas em dois tenants, papel padrão e perfil no tenant da conta, conta de um tenant sem acesso
  ao outro, papel de outro tenant recusado, login sem saber o tenant e o tenant no scope.

      mix test --include integration
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @elixir Path.expand("../../..", __DIR__)
  @root Path.expand("../../tmp/integration_tenant_accounts", __DIR__)

  @flow ~S"""
  alias Demo.Accounts.User
  alias Demo.Platform.Tenant
  system = Hidra.Actor.system()
  :ok = Demo.Access.Seeds.run()

  new_tenant = fn slug ->
    Tenant
    |> Ash.Changeset.for_create(:create, %{name: slug, slug: slug}, actor: system)
    |> Ash.create!()
  end

  a = new_tenant.("a")
  b = new_tenant.("b")
  strategy = AshAuthentication.Info.strategy!(User, :password)

  register = fn email, tenant ->
    params = %{"email" => email, "password" => "senha-forte-123", "password_confirmation" => "senha-forte-123"}
    AshAuthentication.Strategy.action(strategy, :register, params, tenant: tenant)
  end

  {:ok, ana} = register.("ana@x.com", a.id)
  {:ok, bia} = register.("bia@x.com", b.id)
  IO.puts("TENANT_DA_CONTA=#{ana.tenant_id == a.id}")

  ana = Ash.load!(ana, [:role, :profile], actor: system)
  IO.puts("PAPEL_DO_TENANT=#{ana.role.tenant_id == a.id and ana.role.key == "member"}")
  IO.puts("PERFIL_DO_TENANT=#{match?(%Ash.Union{type: :product}, ana.profile)}")

  IO.puts("SEM_TENANT=#{match?({:error, _}, register.("cai@x.com", nil))}")

  admin_a = %{id: Ash.UUID.generate(), tenant_id: a.id, role: %{permissions: [:users_read]}}
  emails = User |> Ash.read!(actor: admin_a) |> Enum.map(&to_string(&1.email))
  IO.puts("LEITURA_DO_TENANT=#{emails == ["ana@x.com"]}")

  role_b = Demo.Access.Role |> Ash.read!(actor: system) |> Enum.find(&(&1.tenant_id == b.id and &1.realm == :product))
  assign = ana |> Ash.Changeset.for_update(:assign_role, %{role_id: role_b.id}, actor: system) |> Ash.update()
  IO.puts("PAPEL_DE_OUTRO_TENANT=#{match?({:error, _}, assign)}")

  login = AshAuthentication.Strategy.action(strategy, :sign_in, %{"email" => "bia@x.com", "password" => "senha-forte-123"})
  IO.puts("LOGIN_SEM_TENANT=#{match?({:ok, %{id: id}} when id == bia.id, login)}")
  IO.puts("SCOPE=#{Hidra.Access.Tenant.of(bia) == b.id}")

  # Logout de conta com tenant: o token é global (login sem tenant), mas o Hidra.Access.Plug põe o
  # tenant da conta no conn. O logout revoga mesmo assim e a sessão do socket deixa de valer.
  {:ok, signed} = login
  token = signed.__metadata__.token
  alias Hidra.Account.SocketSession

  {:ok, socket} =
    SocketSession.connect(%{assigns: %{}}, :demo, token,
      load: &Hidra.Access.Session.active_user/1,
      tenant: &Hidra.Access.Tenant.of/1
    )

  conn =
    %Plug.Conn{req_headers: [{"authorization", "Bearer " <> token}]}
    |> Plug.Conn.assign(:current_user, signed)
    |> Hidra.Access.Plug.call(Demo.Scope)

  IO.puts("CONN_COM_TENANT=#{Ash.PlugHelpers.get_tenant(conn) == b.id}")
  conn = SocketSession.sign_out(conn, :demo)
  IO.puts("LOGOUT_REVOGA=#{Hidra.Account.Token.user(:demo, token) == :error}")
  IO.puts("LOGOUT_FECHA_SESSAO=#{SocketSession.revalidate(socket) == {:error, :session_expired}}")
  IO.puts("TENANT_PRESERVADO=#{Ash.PlugHelpers.get_tenant(conn) == b.id}")

  # Diagnóstico do GET /api/session (Hidra.Account.Credential.unavailable?/2), que só roda depois de
  # o AshAuthentication recusar o token. Com um token válido, é o caso de uma falha passageira de
  # leitura que passou antes do diagnóstico: 503 (true). Revogado, forjado ou sem formato: 401.
  alias Hidra.Account.Credential
  {:ok, again} = AshAuthentication.Strategy.action(strategy, :sign_in, %{"email" => "bia@x.com", "password" => "senha-forte-123"})
  fresh = again.__metadata__.token
  [header, payload, _signature] = String.split(fresh, ".")
  IO.puts("CRED_FALHA_PASSAGEIRA=#{Credential.unavailable?(:demo, fresh)}")
  IO.puts("CRED_REVOGADO=#{not Credential.unavailable?(:demo, token)}")
  IO.puts("CRED_FORJADO=#{not Credential.unavailable?(:demo, Enum.join([header, payload, "assinatura"], "."))}")
  IO.puts("CRED_SEM_FORMATO=#{not Credential.unavailable?(:demo, "nao-e-token")}")
  """

  setup_all do
    File.rm_rf!(@root)

    files = %{
      "mix.exs" => """
      defmodule Demo.MixProject do
        use Mix.Project

        def project, do: [app: :demo, version: "0.1.0", elixir: "~> 1.18", deps: deps()]
        def application, do: [extra_applications: [:logger], mod: {Demo.Application, []}]

        defp deps do
          [
            {:hidra, path: #{inspect(Path.join(@elixir, "hidra"))}, override: true},
            {:hidra_accounts, path: #{inspect(Path.join(@elixir, "hidra_accounts"))}, override: true},
            {:hidra_rbac, path: #{inspect(Path.join(@elixir, "hidra_rbac"))}, override: true},
            {:hidra_tenant, path: #{inspect(Path.join(@elixir, "hidra_tenant"))}},
            {:ash, "~> 3.33"},
            {:ash_authentication, "~> 4.15"},
            {:igniter, "~> 0.8", only: [:dev, :test]},
            {:simple_sat, "~> 0.1"}
          ]
        end
      end
      """,
      ".formatter.exs" =>
        ~s|[inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]]\n|,
      "config/config.exs" => ~s|import Config\nimport_config "\#{config_env()}.exs"\n|,
      "config/dev.exs" => "import Config\n",
      "config/test.exs" => "import Config\n",
      "config/prod.exs" => "import Config\n",
      "test/test_helper.exs" => "ExUnit.start()\n",
      "lib/demo.ex" => ~s|defmodule Demo do\n  @moduledoc "Demo."\nend\n|,
      "lib/demo/application.ex" => """
      defmodule Demo.Application do
        @moduledoc false
        use Application

        @impl true
        def start(_type, _args),
          do: Supervisor.start_link([], strategy: :one_for_one, name: Demo.Supervisor)
      end
      """
    }

    for {path, content} <- files, do: write(path, content)
    {_out, 0} = mix(["deps.get"])
    {out, status} = mix(["hidra.install", "--with", "accounts,rbac,tenant", "--yes"])
    %{install_out: out, install_status: status}
  end

  defp ets_all do
    Path.wildcard(Path.join(@root, "lib/demo/{accounts,access,platform}/*.ex"))
    |> Enum.filter(&(File.read!(&1) =~ ~r/use (Ash|Hidra)\.Resource,/))
    |> Enum.each(&use_ets/1)
  end

  test "instala e compila sem achado do Hidra", %{install_out: out, install_status: status} do
    assert status == 0, out
    ets_all()
    {out, 0} = mix(["compile"])
    refute out =~ "[tenant/", out
    refute out =~ "[rbac/", out
  end

  test "fluxo real com dois tenants" do
    ets_all()
    write("flow.exs", @flow)
    {out, status} = mix(["run", "flow.exs"])
    assert status == 0, out

    for line <- ~w(TENANT_DA_CONTA PAPEL_DO_TENANT PERFIL_DO_TENANT SEM_TENANT LEITURA_DO_TENANT
                   PAPEL_DE_OUTRO_TENANT LOGIN_SEM_TENANT SCOPE CONN_COM_TENANT LOGOUT_REVOGA
                   LOGOUT_FECHA_SESSAO TENANT_PRESERVADO CRED_FALHA_PASSAGEIRA CRED_REVOGADO
                   CRED_FORJADO CRED_SEM_FORMATO) do
      assert out =~ "#{line}=true", "#{line} falhou:\n#{out}"
    end
  end

  defp use_ets(full) do
    source = File.read!(full)

    unless source =~ "Ash.DataLayer.Ets" do
      File.write!(
        full,
        Regex.replace(
          ~r/use (Ash|Hidra)\.Resource,\n/,
          source,
          "use \\1.Resource,\n    data_layer: Ash.DataLayer.Ets,\n",
          global: false
        )
      )
    end
  end

  defp write(path, content) do
    full = Path.join(@root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end

  defp mix(args),
    do: System.cmd("mix", args, cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", "dev"}])
end
