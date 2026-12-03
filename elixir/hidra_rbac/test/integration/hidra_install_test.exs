defmodule Hidra.Integration.HidraInstallTest do
  @moduledoc """
  Roda `mix hidra.install` num projeto Mix de verdade (Ash, AshAuthentication e o Hidra por path),
  compila e executa o fluxo real: seed dos papéis, cadastro por senha, login e permissões.

      mix test --include integration

  O projeto não tem Postgres: depois da instalação, `User` e `Token` passam para ETS só para o
  teste (o data layer padrão não faz o upsert que os tokens do AshAuthentication precisam).
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @elixir Path.expand("../../..", __DIR__)
  @hidra Path.join(@elixir, "hidra")
  @root Path.expand("../../tmp/integration_install", __DIR__)

  @flow ~S"""
  alias Demo.Accounts.User
  :ok = Demo.Access.Seeds.run()
  :ok = Demo.Access.Seeds.run()
  roles = Ash.read!(Demo.Access.Role, actor: Hidra.Access.system_actor())
  IO.puts("PAPEIS=" <> (roles |> Enum.map(&"#{&1.key}:#{&1.realm}") |> Enum.sort() |> Enum.join(",")))

  strategy = AshAuthentication.Info.strategy!(User, :password)
  params = %{"email" => "ana@x.com", "password" => "senha-forte-123", "password_confirmation" => "senha-forte-123"}
  {:ok, user} = AshAuthentication.Strategy.action(strategy, :register, params)
  IO.puts("CADASTRO=#{user.realm}:#{user.status}")

  user = Ash.load!(user, [:role, :profile], actor: Hidra.Access.system_actor())
  IO.puts("PAPEL=#{user.role.key} PERFIL=#{match?(%Ash.Union{type: :product}, user.profile)}")

  {:ok, signed} = AshAuthentication.Strategy.action(strategy, :sign_in, %{"email" => "ana@x.com", "password" => "senha-forte-123"})
  {:ok, member} = Hidra.Access.load_role(signed)
  IO.puts("LOGIN=#{signed.id == user.id} USERS_READ=#{Hidra.Access.can?(member, :users_read)}")
  {:ok, read} = Ash.read(User, actor: member)
  IO.puts("LEITURA=#{length(read)}")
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
            {:hidra, path: #{inspect(@hidra)}},
            {:hidra_accounts, path: #{inspect(Path.join(@elixir, "hidra_accounts"))}},
            {:hidra_rbac, path: #{inspect(Path.join(@elixir, "hidra_rbac"))}},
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
    {out, status} = mix(["hidra.install", "--yes"])
    %{install_out: out, install_status: status}
  end

  test "o instalador termina sem erro e o projeto compila sem achado do Hidra",
       %{install_out: out, install_status: status} do
    assert status == 0, out
    refute out =~ "[rbac/", out

    for file <- ["lib/demo/accounts/user.ex", "lib/demo/accounts/token.ex"], do: use_ets(file)
    {out, 0} = mix(["compile"])
    refute out =~ "[rbac/", out
    refute out =~ "[api/", out
    refute out =~ "forbidden reference", out
  end

  test "rodar o instalador de novo não muda o código" do
    before = snapshot()
    {_out, 0} = mix(["hidra.install", "--yes"])
    assert snapshot() == before
  end

  test "os testes de acesso gerados no projeto passam" do
    for file <- ["lib/demo/accounts/user.ex", "lib/demo/accounts/token.ex"], do: use_ets(file)
    assert File.exists?(Path.join(@root, "test/demo/access_test.exs"))

    {out, status} =
      System.cmd("mix", ["test", "test/demo/access_test.exs"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    assert status == 0, out
    assert out =~ "6 tests, 0 failures"

    assert File.read!(Path.join(@root, "priv/repo/seeds.exs")) =~
             ~s|.dev_owner("dono@exemplo.test", "|
  end

  test "fluxo real: seed, cadastro por senha, login e permissões" do
    for file <- ["lib/demo/accounts/user.ex", "lib/demo/accounts/token.ex"], do: use_ets(file)
    write("flow.exs", @flow)
    {out, 0} = mix(["run", "flow.exs"])

    assert out =~ "PAPEIS=member:backoffice,member:product,owner:backoffice"
    assert out =~ "CADASTRO=product:active"
    assert out =~ "PAPEL=member PERFIL=true"
    assert out =~ "LOGIN=true USERS_READ=false"
    assert out =~ "LEITURA=0"
  end

  @plan ~S"""
  {"steps": [
    {"gen": "resource", "args": ["Invitations.Invitation"], "opts": {"attrs": "email:string:required,note:string"}},
    {"gen": "action", "args": ["Invitations.Invitation", "accept"], "opts": {"type": "update", "own": true}},
    {"gen": "permission", "args": ["invitations_send", "Enviar convites"]},
    {"gen": "action", "args": ["Invitations.Invitation", "resend"], "opts": {"type": "update", "permission": "invitations_send"}}
  ]}
  """

  test "catálogo e plano: validate, apply e o teste de acesso gerado" do
    {out, 0} = mix(["hidra.gen", "--list", "--format", "json"])
    catalog = out |> String.split("\n", trim: true) |> List.last() |> Jason.decode!()

    assert Enum.map(catalog["generators"], & &1["name"]) ==
             ~w(domain resource action permission audit)

    write("ruim.json", ~s({"steps": [{"gen": "resouce", "args": []}]}))
    {out, 1} = mix(["hidra.plan", "validate", "ruim.json"])
    assert out =~ ~s(passo 1: gerador \\"resouce\\" não existe)

    write("plano.json", @plan)
    {out, 0} = mix(["hidra.plan", "validate", "plano.json"])
    assert out =~ ~s({"ok":true,"steps":4})

    {out, 0} = mix(["hidra.plan", "apply", "plano.json", "--yes", "--no-check"])
    result = out |> String.split("\n", trim: true) |> List.last() |> Jason.decode!()
    assert result["ok"]
    assert "lib/demo/invitations/invitation.ex" in result["files"]
    assert Enum.any?(result["todo"], &(&1 =~ ":accept"))

    for file <- [
          "lib/demo/accounts/user.ex",
          "lib/demo/accounts/token.ex",
          "lib/demo/invitations/invitation.ex"
        ],
        do: use_ets(file)

    {out, 0} = mix(["compile"])
    refute out =~ "[rbac/", out
    refute out =~ "[api/", out

    {out, status} =
      System.cmd("mix", ["test", "test/demo/invitations/invitation_test.exs"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    assert status == 0, out
    assert out =~ "3 tests, 0 failures"

    before = snapshot()
    {_out, 0} = mix(["hidra.plan", "apply", "plano.json", "--yes", "--no-check"])
    after_apply = snapshot()
    changed = for {path, code} <- after_apply, before[path] != code, do: {path, code}
    assert changed == []
  end

  defp use_ets(path) do
    full = Path.join(@root, path)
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

  defp snapshot do
    Path.wildcard(Path.join(@root, "{lib,config,test}/**/*.{ex,exs}"))
    |> Enum.reject(&String.ends_with?(&1, ["user.ex", "token.ex", "invitation.ex"]))
    |> Map.new(&{&1, File.read!(&1)})
  end

  defp write(path, content) do
    full = Path.join(@root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end

  defp mix(args),
    do: System.cmd("mix", args, cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", "dev"}])
end
