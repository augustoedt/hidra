defmodule Hidra.Integration.RatelimitTest do
  @moduledoc """
  `mix hidra.install --with accounts,rbac,ratelimit` num projeto Mix de verdade: o login nasce com
  limite (10 por minuto por email e IP), a regra `ratelimit/auth-limited` barra a compilação sem
  ele, e o `--rate-limit` dos geradores limita uma operação.

      mix test --include integration
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @elixir Path.expand("../../..", __DIR__)
  @hidra Path.join(@elixir, "hidra")
  @root Path.expand("../../tmp/integration_ratelimit", __DIR__)
  @ets ~w(user.ex token.ex backoffice_profile.ex product_profile.ex)
       |> Enum.map(&"lib/demo/accounts/#{&1}")

  @flow ~S"""
  alias Demo.Accounts.User
  :ok = Demo.Access.Seeds.run()
  strategy = AshAuthentication.Info.strategy!(User, :password)
  params = %{"email" => "ana@x.com", "password" => "senha-forte-123", "password_confirmation" => "senha-forte-123"}
  {:ok, _} = AshAuthentication.Strategy.action(strategy, :register, params)

  attempt = fn email ->
    AshAuthentication.Strategy.action(strategy, :sign_in, %{"email" => email, "password" => "errada-123456"})
  end

  results = for _ <- 1..11, do: attempt.("bia@x.com")
  flags = Enum.map(results, fn {:error, error} -> Hidra.RateLimit.limited?(error); _ -> false end)
  IO.puts("LOGIN=#{Enum.count(flags, & &1)}:#{List.last(flags)}")
  {:error, other} = attempt.("carla@x.com")
  IO.puts("OUTRA=#{Hidra.RateLimit.limited?(other)}")

  actor = %{id: Ash.UUID.generate(), role: %{permissions: [:emails_enviar]}}
  calls = for _ <- 1..3, do: Demo.Integracoes.enviar_email(%{"para" => "x"}, actor: actor)
  IO.puts("INTEGRACAO=" <> Enum.map_join(calls, ",", fn {:ok, _} -> "ok"; {:error, e} -> if(Hidra.RateLimit.limited?(e), do: "limitado", else: "erro") end))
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
        def start(_type, _args) do
          children = []
          Supervisor.start_link(children, strategy: :one_for_one, name: Demo.Supervisor)
        end
      end
      """
    }

    for {path, content} <- files, do: write(path, content)
    {_out, 0} = mix(["deps.get"])
    {out, status} = mix(["hidra.install", "--with", "accounts,rbac,ratelimit", "--yes"])
    %{install_out: out, install_status: status}
  end

  test "instala com o login limitado, e a regra barra o check sem o limite", %{
    install_out: out,
    install_status: status
  } do
    assert status == 0, out
    user = File.read!(Path.join(@root, "lib/demo/accounts/user.ex"))
    assert user =~ "AshRateLimiter"
    assert user =~ ~r/action\(?\s*:sign_in_with_password,/
    assert File.read!(Path.join(@root, "lib/demo/application.ex")) =~ "Demo.Hammer"

    without =
      Regex.replace(~r/\n\s*action :sign_in_with_password,.*?auth_key\/2\n/s, user, "\n")

    assert without != user
    write("lib/demo/accounts/user.ex", without)
    # Como no hidra.check: as regras dos verifiers saem como aviso, e o check as trata como erro.
    {out, status} = mix(["compile", "--warnings-as-errors", "--all-warnings"])
    write("lib/demo/accounts/user.ex", user)

    refute status == 0
    assert out =~ "[ratelimit/auth-limited]"
  end

  test "fluxo real: a 11ª tentativa seguida é barrada, outra conta não; --rate-limit na integração" do
    {out, status} =
      mix(
        ~w(hidra.gen.integration Integracoes.Email --actions enviar --permission emails_enviar --rate-limit 2/min --yes)
      )

    assert status == 0, out

    for file <- @ets, do: use_ets(file)
    write("flow.exs", @flow)
    {out, status} = mix(["run", "flow.exs"])

    assert status == 0, out
    assert out =~ "LOGIN=1:true", out
    assert out =~ "OUTRA=false", out
    assert out =~ "INTEGRACAO=ok,ok,limitado", out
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

  defp write(path, content) do
    full = Path.join(@root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end

  defp mix(args),
    do: System.cmd("mix", args, cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", "dev"}])
end
