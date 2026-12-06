defmodule Hidra.Integration.HidraInstallAccountsTest do
  @moduledoc """
  `mix hidra.install --with accounts` num projeto Mix de verdade: só contas, sem RBAC (ADR 0021).
  Compila, cadastra uma conta por senha (realm `product`, com perfil) e confere que não há papel.

      mix test --include integration
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @elixir Path.expand("../../..", __DIR__)
  @hidra Path.join(@elixir, "hidra")
  @root Path.expand("../../tmp/integration_accounts", __DIR__)

  @flow ~S"""
  alias Demo.Accounts.User
  strategy = AshAuthentication.Info.strategy!(User, :password)
  params = %{"email" => "ana@x.com", "password" => "senha-forte-123", "password_confirmation" => "senha-forte-123"}
  {:ok, user} = AshAuthentication.Strategy.action(strategy, :register, params)
  IO.puts("CADASTRO=#{user.realm}:#{user.status}")
  user = Ash.load!(user, [:profile], actor: Hidra.Actor.system())
  IO.puts("PERFIL=#{match?(%Ash.Union{type: :product}, user.profile)}")
  IO.puts("PAPEL=#{Ash.Resource.Info.relationship(User, :role) != nil}")

  # Sem o rbac, a suspensão vale no caminho do token e da sessão (`get_by_subject`).
  {:ok, signed} = AshAuthentication.Strategy.action(strategy, :sign_in, %{"email" => "ana@x.com", "password" => "senha-forte-123"})
  {:ok, claims, _} = AshAuthentication.Jwt.verify(signed.__metadata__.token, :demo)
  ativa = match?({:ok, _}, AshAuthentication.subject_to_user(claims["sub"], User))
  Ash.Seed.update!(user, %{status: :suspended})
  suspensa = match?({:ok, _}, AshAuthentication.subject_to_user(claims["sub"], User))
  IO.puts("TOKEN_ATIVA=#{ativa} TOKEN_SUSPENSA=#{suspensa}")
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
    {out, status} = mix(["hidra.install", "--with", "accounts", "--yes"])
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

  test "fluxo real: cadastro por senha, perfil e nenhum papel" do
    for file <- ["lib/demo/accounts/user.ex", "lib/demo/accounts/token.ex"], do: use_ets(file)
    write("flow.exs", @flow)
    {out, 0} = mix(["run", "flow.exs"])

    assert out =~ "CADASTRO=product:active"
    assert out =~ "PERFIL=true"
    assert out =~ "PAPEL=false"
    assert out =~ "TOKEN_ATIVA=true TOKEN_SUSPENSA=false"
  end

  test "módulo de integração sem o rbac: policy que exige ator; os testes gerados passam" do
    {out, status} = mix(~w(hidra.gen.integration Integracoes.Cep --actions buscar --yes))
    assert status == 0, out

    cep = File.read!(Path.join(@root, "lib/demo/integracoes/cep.ex"))
    assert cep =~ "authorize_if(actor_present())" or cep =~ "authorize_if actor_present()"
    refute cep =~ "permissions do"

    for file <- ["lib/demo/accounts/user.ex", "lib/demo/accounts/token.ex"], do: use_ets(file)

    {out, status} =
      System.cmd("mix", ["test", "test/demo/integracoes"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    assert status == 0, out
    assert out =~ "2 tests, 0 failures"
  end

  @plan ~S"""
  {"steps": [
    {"gen": "resource", "args": ["Invitations.Invitation"], "opts": {"attrs": "email:string:required,note:string"}},
    {"gen": "action", "args": ["Invitations.Invitation", "accept"], "opts": {"type": "update", "own": true}},
    {"gen": "permission", "args": ["invitations_send", "Enviar convites"]},
    {"gen": "action", "args": ["Invitations.Invitation", "resend"], "opts": {"type": "update", "permission": "invitations_send"}}
  ]}
  """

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
