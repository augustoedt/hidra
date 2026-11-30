defmodule Hidra.Integration.HidraTenantTest do
  @moduledoc """
  `mix hidra.install --with tenant` num projeto Mix de verdade, só com o núcleo e o tenant
  (ADR 0022): gera um resource de tenant, um global e um com unidade, roda os testes gerados (acesso e
  isolamento) e confere que resource sem declaração é acusado na compilação.

      mix test --include integration
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 900_000

  @elixir Path.expand("../../..", __DIR__)
  @root Path.expand("../../tmp/integration_tenant", __DIR__)

  setup_all do
    File.rm_rf!(@root)

    files = %{
      "mix.exs" => """
      defmodule Demo.MixProject do
        use Mix.Project

        def project, do: [app: :demo, version: "0.1.0", elixir: "~> 1.18", deps: deps()]
        def application, do: [extra_applications: [:logger]]

        defp deps do
          [
            {:hidra, path: #{inspect(Path.join(@elixir, "hidra"))}, override: true},
            {:hidra_tenant, path: #{inspect(Path.join(@elixir, "hidra_tenant"))}},
            {:ash, "~> 3.33"},
            {:igniter, "~> 0.8", only: [:dev, :test]},
            {:simple_sat, "~> 0.1"}
          ]
        end
      end
      """,
      ".formatter.exs" =>
        ~s|[inputs: ["{mix,.formatter}.exs", "{config,lib,test}/**/*.{ex,exs}"]]\n|,
      "config/config.exs" => "import Config\n",
      "test/test_helper.exs" => "ExUnit.start()\n",
      "lib/demo.ex" => ~s|defmodule Demo do\n  @moduledoc "Demo."\nend\n|
    }

    for {path, content} <- files, do: write(path, content)
    {_out, 0} = mix(["deps.get"])
    {out, status} = mix(["hidra.install", "--with", "tenant", "--yes"])
    assert status == 0, out

    {out, status} = mix(~w(hidra.gen.resource Blog.Post --attrs title:string --tenant --yes))
    assert status == 0, out

    {out, status} =
      mix(["hidra.gen.resource", "Catalog.Plan", "--global", "ADR-0001: planos iguais", "--yes"])

    assert status == 0, out

    {out, status} = mix(~w(hidra.tenant.install --units --yes))
    assert status == 0, out

    {out, status} =
      mix(~w(hidra.gen.resource Sales.Goal --attrs title:string --tenant --unit --yes))

    assert status == 0, out

    for file <- ~w(platform/tenant platform/unit blog/post catalog/plan sales/goal),
        do: use_ets("lib/demo/#{file}.ex")

    :ok
  end

  test "compila sem achado e os testes gerados (acesso e isolamento) passam" do
    {out, 0} = mix(["compile"])
    refute out =~ "[tenant/", out

    {out, status} = mix(["test"], "test")
    assert status == 0, out
    assert out =~ ~r/\b0 failures/

    assert File.read!(Path.join(@root, "test/demo/blog/post_test.exs")) =~
             "isolamento entre tenants"
  end

  test "resource sem declaração é acusado na compilação, com a correção" do
    {_out, 0} =
      mix(~w(ash.gen.resource Demo.Blog.Loose --uuid-primary-key id --default-actions read --yes))

    use_ets("lib/demo/blog/loose.ex")
    {out, _status} = mix(["compile", "--force"])
    File.rm!(Path.join(@root, "lib/demo/blog/loose.ex"))

    assert out =~ "[tenant/declared] Demo.Blog.Loose não diz se é de tenant ou global"
    assert out =~ "mix hidra.explain tenant/declared"
  end

  test "hidra.explain e hidra.info conhecem o módulo" do
    {out, 0} = mix(["hidra.explain", "tenant/declared"])
    assert out =~ "Resource sem declaração de tenant."

    {out, 0} = mix(["hidra.explain", "--list"])
    assert out =~ "tenant/global-needs-reason"
  end

  defp use_ets(path) do
    full = Path.join(@root, path)
    source = File.read!(full)

    unless source =~ "Ash.DataLayer.Ets" do
      File.write!(
        full,
        Regex.replace(
          ~r/use Ash\.Resource,/,
          source,
          "use Ash.Resource,\n    data_layer: Ash.DataLayer.Ets,",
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

  defp mix(args, env \\ "dev"),
    do: System.cmd("mix", args, cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", env}])
end
