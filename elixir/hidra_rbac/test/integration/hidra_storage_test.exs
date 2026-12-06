defmodule Hidra.Integration.StorageTest do
  @moduledoc """
  `mix hidra.install --with accounts,rbac,storage` num projeto Mix de verdade e
  `mix hidra.gen.attachment`: o teste gerado anexa um arquivo (serviço Test), baixa o conteúdo de
  volta, remove, e recusa quem só lê.

      mix test --include integration
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @elixir Path.expand("../../..", __DIR__)
  @hidra Path.join(@elixir, "hidra")
  @root Path.expand("../../tmp/integration_storage", __DIR__)
  @ets ~w(accounts/user.ex accounts/token.ex accounts/backoffice_profile.ex storage/blob.ex storage/attachment.ex
          accounts/product_profile.ex arquivos/documento.ex)
       |> Enum.map(&"lib/demo/#{&1}")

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
    {out, status} = mix(["hidra.install", "--with", "accounts,rbac,storage", "--yes"])
    %{install_out: out, install_status: status}
  end

  test "instala o storage e o teste gerado do anexo passa (anexa, baixa, remove, recusa)", %{
    install_out: out,
    install_status: status
  } do
    assert status == 0, out
    assert File.read!(Path.join(@root, "lib/demo/storage/blob.ex")) =~ "AshStorage.BlobResource"

    assert File.read!(Path.join(@root, "test/test_helper.exs")) =~
             "AshStorage.Service.Test.start()"

    for args <- [
          ~w(hidra.gen.resource Arquivos.Documento --attrs titulo:string --label documentos --yes),
          ~w(hidra.gen.attachment Arquivos.Documento arquivo --yes),
          ~w(hidra.gen.attachment Arquivos.Documento anexos --many --yes)
        ] do
      {out, status} = mix(args)
      assert status == 0, out
    end

    documento = File.read!(Path.join(@root, "lib/demo/arquivos/documento.ex"))
    assert documento =~ ~r/has_one_attached\(?\s*:arquivo/
    assert documento =~ ~r/has_many_attached\(?\s*:anexos/
    assert documento =~ ":attach_arquivo"

    attachment = File.read!(Path.join(@root, "lib/demo/storage/attachment.ex"))
    assert attachment =~ "accessing_from(Demo.Arquivos.Documento, :arquivo)"
    assert attachment =~ "accessing_from(Demo.Arquivos.Documento, :anexos)"

    assert File.read!(Path.join(@root, "config/test.exs")) =~ "AshStorage.Service.Test"
    assert File.read!(Path.join(@root, "config/dev.exs")) =~ "AshStorage.Service.Disk"
    assert File.read!(Path.join(@root, "config/runtime.exs")) =~ "STORAGE_BUCKET"

    for file <- @ets, do: use_ets(file)

    {out, status} =
      System.cmd("mix", ["test", "test/demo/arquivos", "test/demo/storage"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    assert status == 0, out
    assert out =~ ~r/[0-9]+ tests, 0 failures/
  end

  defp use_ets(path) do
    full = Path.join(@root, path)
    source = File.read!(full)

    unless source =~ "Ash.DataLayer.Ets" do
      File.write!(
        full,
        Regex.replace(
          ~r/use (Ash|Hidra)\.Resource,\s*/,
          source,
          "use \\1.Resource,\n    data_layer: Ash.DataLayer.Ets,\n    ",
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
