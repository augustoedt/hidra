defmodule Hidra.Integration.HidraCheckAshTest do
  @moduledoc """
  Gera um projeto com Ash, AshJsonApi e Boundary de verdade, com `Hidra.Domain` ligado, e
  confere que os verifiers e o Boundary viram achados do `mix hidra.check`.

      mix test --include integration

  O projeto é criado uma vez (as dependências levam minutos para compilar); cada teste planta
  uma violação e desfaz no fim.
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @hidra Path.expand("../..", __DIR__)
  @root Path.expand("../../tmp/integration_ash", __DIR__)

  @user """
  defmodule Demo.Accounts.User do
    @moduledoc "User."
    use Ash.Resource,
      domain: Demo.Accounts,
      data_layer: Ash.DataLayer.Ets,
      authorizers: [Ash.Policy.Authorizer],
      extensions: [AshJsonApi.Resource]

    json_api do
      type "user"
    end

    attributes do
      uuid_primary_key :id
      attribute :email, :string, public?: true
    end

    actions do
      defaults [:read]

      read :list do
        pagination offset?: true, default_limit: 25
      end
    end

    policies do
      policy always() do
        authorize_if actor_present()
      end
    end
  end
  """

  setup_all do
    File.rm_rf!(@root)

    files = %{
      # O resource aparece num teste (struct/resource-has-access-test), como num projeto real.
      "test/demo/accounts/user_test.exs" => """
      defmodule Demo.Accounts.UserTest do
        use ExUnit.Case
        alias Demo.Accounts.User

        test "o resource existe", do: assert(Code.ensure_loaded?(User))
      end
      """,
      "mix.exs" => """
      defmodule Demo.MixProject do
        use Mix.Project

        def project do
          [
            app: :demo,
            version: "0.1.0",
            elixir: "~> 1.18",
            compilers: [:boundary] ++ Mix.compilers(),
            deps: [
              {:hidra, path: #{inspect(@hidra)}},
              {:ash_json_api, "~> 1.7"},
              {:boundary, "~> 0.12", runtime: false},
              {:open_api_spex, "~> 3.16"},
              {:simple_sat, "~> 0.1"}
            ]
          ]
        end
      end
      """,
      ".formatter.exs" =>
        ~s|[inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]]\n|,
      ".credo.exs" => ~s|%{configs: [%{name: "default", plugins: [{Hidra.Credo, []}]}]}\n|,
      "config/config.exs" => """
      import Config
      config :ash, default_string_length_count: :codepoints
      config :demo, ash_domains: [Demo.Accounts]
      """,
      "test/test_helper.exs" => "ExUnit.start()\n",
      "lib/demo.ex" => """
      defmodule Demo do
        @moduledoc "Demo."
        use Boundary, deps: [], exports: [Accounts]
      end
      """,
      "lib/demo/accounts.ex" => """
      defmodule Demo.Accounts do
        @moduledoc "Accounts."
        use Ash.Domain, otp_app: :demo, extensions: [AshJsonApi.Domain, Hidra.Domain]
        use Boundary, deps: [], exports: []

        resources do
          resource Demo.Accounts.User do
            define :list_users, action: :list
          end
        end

        json_api do
          routes do
            base_route "/users", Demo.Accounts.User do
              index :list
            end
          end
        end
      end
      """,
      "lib/demo/accounts/user.ex" => @user,
      "lib/demo_web.ex" => """
      defmodule DemoWeb do
        @moduledoc "Web."
        use Boundary, deps: [Demo], exports: []
      end
      """,
      "lib/demo_web/api_router.ex" => """
      defmodule DemoWeb.ApiRouter do
        @moduledoc "API."
        use AshJsonApi.Router, domains: [Demo.Accounts], open_api_title: "Demo", open_api_version: "1.0"
      end
      """,
      "lib/demo_web/user_live.ex" => """
      defmodule DemoWeb.UserLive do
        @moduledoc "Tela."
        def users(actor), do: Demo.Accounts.list_users!(actor: actor)
      end
      """
    }

    for {path, content} <- files, do: write(path, content)
    {_out, 0} = mix(["deps.get"])
    {_out, 0} = mix(["format"])
    {_out, _status} = mix(["compile"])
    {_out, 0} = mix(["hidra.openapi"])
    :ok
  end

  test "projeto Ash limpo passa" do
    {out, status} = mix(["hidra.check", "--format", "json"])
    assert status == 0, out
    assert %{"status" => "passed", "findings" => []} = json(out)
  end

  test "hidra.info devolve o manifest do projeto em JSON" do
    {out, 0} = mix(["hidra.info", "--format", "json"])
    info = json(out)

    [resource] = info["resources"]
    assert Enum.any?(resource["actions"], &(&1["name"] == "list"))
    assert %{"realms" => _, "permission_catalog" => _} = info

    {out, 0} = mix(["hidra.info", "--format", "json", "--full"])
    assert Enum.any?(json(out)["manifest"]["entrypoints"], &(&1["action"]["name"] == "list"))
  end

  test "rota index sem paginação vira achado api/index-paginated no arquivo do domain" do
    plant(
      "lib/demo/accounts/user.ex",
      String.replace(@user, ~r/read :list do.*?end\n/s, "read :list\n")
    )

    {out, 1} = mix(["hidra.check", "--format", "json"])
    assert [finding] = json(out)["findings"]
    assert finding["rule"] == "api/index-paginated"
    assert finding["file"] == "lib/demo/accounts.ex"
    assert finding["message"] =~ "Demo.Accounts.User, rota index :list"
    assert finding["fix"] =~ "pagination"
  end

  test "a web referenciando um resource vira achado boundary/forbidden-reference" do
    plant("lib/demo_web/new_user.ex", """
    defmodule DemoWeb.NewUser do
      @moduledoc "Tela."
      def new, do: %Demo.Accounts.User{}
    end
    """)

    {out, 1} = mix(["hidra.check", "--format", "json"])
    assert [finding] = json(out)["findings"]
    assert finding["rule"] == "boundary/forbidden-reference"
    assert {finding["file"], finding["line"]} == {"lib/demo_web/new_user.ex", 3}
    assert finding["fix"] =~ "code interface"
  end

  test "contrato: hidra.openapi grava o arquivo e o check acusa a API que mudou sem ele" do
    {out, 0} = mix(["hidra.openapi", "--check"])
    assert %{"ok" => true, "file" => "priv/openapi.json", "operations" => 1} = json(out)
    assert File.read!(Path.join(@root, "priv/openapi.json")) =~ ~s("/users")

    plant(
      "lib/demo/accounts/user.ex",
      String.replace(
        @user,
        "attribute :email, :string, public?: true",
        "attribute :email, :string, public?: true\n      attribute :name, :string, public?: true"
      )
    )

    {out, 1} = mix(["hidra.check", "--format", "json"])
    assert [finding] = json(out)["findings"]
    assert finding["rule"] == "api/contract-versioned"
    assert finding["file"] == "priv/openapi.json"
    assert finding["fix"] =~ "mix hidra.openapi"
  end

  test "lint de estrutura: schema Ecto, Ecto.Query no negócio e service solto (ADR 0021)" do
    plant("lib/demo/blog/post.ex", """
    defmodule Demo.Blog.Post do
      @moduledoc "Post."
      use Ecto.Schema

      schema "posts" do
        field :title, :string
      end
    end
    """)

    plant("lib/demo/blog/post_service.ex", """
    defmodule Demo.Blog.PostService do
      @moduledoc "Publica posts."
      import Ecto.Query

      def recent, do: from(p in "posts", select: p.title)
    end
    """)

    {out, 1} = mix(["hidra.check", "--format", "json"])
    findings = json(out)["findings"]
    rules = findings |> Enum.map(& &1["rule"]) |> MapSet.new()

    for rule <- ~w(struct/no-ecto-schema struct/no-repo-outside-ash struct/known-module-kind),
        do: assert(rule in rules, "#{rule} não apareceu:\n#{out}")

    schema = Enum.find(findings, &(&1["rule"] == "struct/no-ecto-schema"))
    assert schema["file"] == "lib/demo/blog/post.ex"
    assert schema["fix"] =~ "mix hidra.gen.resource"
  end

  # Grava o arquivo e agenda a restauração (ou remoção) ao fim do teste.
  defp plant(path, content) do
    full = Path.join(@root, path)
    original = File.read(full)

    on_exit(fn ->
      case original do
        {:ok, text} -> File.write!(full, text)
        {:error, _} -> File.rm!(full)
      end
    end)

    write(path, content)
    {_out, 0} = mix(["format", path])
  end

  defp write(path, content) do
    full = Path.join(@root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
  end

  defp mix(args),
    do: System.cmd("mix", args, cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", "dev"}])

  defp json(out) do
    [line] =
      out |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "{\"")) |> Enum.take(-1)

    JSON.decode!(line)
  end
end
