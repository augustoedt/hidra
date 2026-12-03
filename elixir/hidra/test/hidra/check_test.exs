defmodule Hidra.CheckTest do
  use ExUnit.Case, async: true

  alias Hidra.Check

  @moduletag :tmp_dir

  defp project(
         tmp_dir,
         credo \\ ~s|%{configs: [%{name: "default", plugins: [{Hidra.Credo, []}]}]}|
       ) do
    File.mkdir_p!(Path.join(tmp_dir, "lib"))
    if credo, do: File.write!(Path.join(tmp_dir, ".credo.exs"), credo)
    tmp_dir
  end

  defp runner(responses) do
    test = self()

    fn args, env ->
      send(test, {:mix, args, env})
      Map.get(responses, hd(args), {"", 0})
    end
  end

  test "passa quando todas as etapas passam", %{tmp_dir: tmp_dir} do
    result = Check.run(root: project(tmp_dir), runner: runner(%{}))

    assert result.status == "passed"
    assert result.findings == []

    assert Enum.map(result.steps, &{&1.name, &1.status}) == [
             {"format", "passed"},
             {"compile", "passed"},
             {"credo", "passed"},
             {"codegen", "skipped"},
             {"openapi", "skipped"},
             {"test", "passed"},
             {"web", "skipped"}
           ]

    assert_received {:mix, ["test"], [{"MIX_ENV", "test"}]}
  end

  test "com web/, a etapa web roda check e lint e traz o achado", %{tmp_dir: tmp_dir} do
    root = project(tmp_dir)
    web = Path.join(tmp_dir, "web")
    File.mkdir_p!(web)
    File.write!(Path.join(web, "package.json"), "{}")
    me = self()

    web_runner = fn args, cd ->
      send(me, {:bun, args, cd})
      if args == ["run", "lint"], do: {"eslint: 1 problem", 1}, else: {"", 0}
    end

    result = Check.run(root: root, runner: runner(%{}), web_runner: web_runner)

    assert result.status == "failed"
    assert [%{rule: "check/web", detail: detail}] = result.findings
    assert detail =~ "eslint"
    assert_received {:bun, ["run", "check"], ^web}
    assert_received {:bun, ["run", "lint"], ^web}
  end

  test "com router do AshJsonApi, a etapa openapi roda e traz o achado", %{tmp_dir: tmp_dir} do
    root = project(tmp_dir)

    File.write!(
      Path.join(root, "lib/router.ex"),
      "defmodule R do\n  use AshJsonApi.Router, domains: []\nend\n"
    )

    stale =
      Jason.encode!(%{
        ok: false,
        findings: [
          %{
            rule: "api/contract-versioned",
            file: "priv/openapi.json",
            message: "O contrato da API está desatualizado.",
            detail: "o contrato gerado difere do arquivo"
          }
        ]
      })

    result =
      Check.run(
        root: root,
        runner: runner(%{"hidra.openapi" => {"Compiling\n" <> stale <> "\n", 1}}),
        only: ["openapi"]
      )

    assert [
             %{
               rule: "api/contract-versioned",
               file: "priv/openapi.json",
               detail: "o contrato gerado difere do arquivo"
             }
           ] =
             result.findings

    assert_received {:mix, ["hidra.openapi", "--check"], []}
  end

  test "sem o módulo api, a etapa openapi fica skipped mesmo com router", %{tmp_dir: tmp_dir} do
    root = project(tmp_dir)

    File.write!(
      Path.join(root, "lib/router.ex"),
      "defmodule R do\n  use AshJsonApi.Router, domains: []\nend\n"
    )

    result =
      Check.run(root: root, runner: runner(%{}), only: ["openapi"], modules: [:core, :accounts])

    assert %{status: "skipped", detail: detail} = Enum.find(result.steps, &(&1.name == "openapi"))
    assert detail =~ "módulo api"
    refute_received {:mix, ["hidra.openapi" | _], _}
  end

  test "para na primeira etapa que falha", %{tmp_dir: tmp_dir} do
    runner = runner(%{"format" => {"  * lib/a.ex\n", 1}})
    result = Check.run(root: project(tmp_dir), runner: runner)

    assert result.status == "failed"
    assert [%{rule: "check/format", file: "lib/a.ex"}] = result.findings
    assert Enum.find(result.steps, &(&1.name == "compile")).status == "not_run"
    refute_received {:mix, ["compile" | _], _}
  end

  test "sem o plugin no .credo.exs falha com check/credo-config", %{tmp_dir: tmp_dir} do
    result = Check.run(root: project(tmp_dir, nil), runner: runner(%{}), only: ["credo"])
    assert [%{rule: "check/credo-config"}] = result.findings
  end

  test "acha credo:disable sem ADR mesmo com disable-for-this-file", %{tmp_dir: tmp_dir} do
    root = project(tmp_dir)

    File.write!(
      Path.join(root, "lib/a.ex"),
      "# credo:disable-for-this-file\ndefmodule A, do: nil\n"
    )

    result = Check.run(root: root, runner: runner(%{}), only: ["credo"])

    assert [%{rule: "docs/no-silent-disable", file: "lib/a.ex", line: 1}] = result.findings
    refute_received {:mix, ["credo" | _], _}
  end

  test "--changed passa só os arquivos Elixir e roda test --stale", %{tmp_dir: tmp_dir} do
    root = project(tmp_dir)
    File.write!(Path.join(root, "lib/a.ex"), "defmodule A, do: nil\n")

    result = Check.run(root: root, runner: runner(%{}), files: ["lib/a.ex", "README.md"])

    assert result.status == "passed"
    assert_received {:mix, ["format", "--check-formatted", "lib/a.ex"], []}
    assert_received {:mix, ["credo", "--strict", "--format", "json", "lib/a.ex"], []}
    assert_received {:mix, ["test", "--stale"], _}
  end

  test "--changed sem arquivo Elixir pula format e credo", %{tmp_dir: tmp_dir} do
    result = Check.run(root: project(tmp_dir), runner: runner(%{}), files: ["README.md"])
    assert Enum.find(result.steps, &(&1.name == "format")).status == "skipped"
    assert Enum.find(result.steps, &(&1.name == "credo")).status == "skipped"
  end

  test "codegen roda quando o projeto usa Ash", %{tmp_dir: tmp_dir} do
    runner = runner(%{"ash.codegen" => {"Pending changes", 1}})
    result = Check.run(root: project(tmp_dir), runner: runner, ash?: true, boundary?: true)
    assert [%{rule: "check/codegen", detail: "Pending changes"}] = result.findings
  end

  test "projeto Ash sem o compilador do Boundary falha antes de compilar", %{tmp_dir: tmp_dir} do
    result = Check.run(root: project(tmp_dir), runner: runner(%{}), ash?: true, boundary?: false)
    assert [%{rule: "check/boundary-config", file: "mix.exs"}] = result.findings
    refute_received {:mix, ["compile" | _], _}
  end

  test "ash_domains? lê o config/config.exs", %{tmp_dir: tmp_dir} do
    refute Hidra.Project.ash_domains?(tmp_dir)
    File.mkdir_p!(Path.join(tmp_dir, "config"))
    File.write!(Path.join(tmp_dir, "config/config.exs"), "import Config\nconfig :ash, x: 1\n")
    refute Hidra.Project.ash_domains?(tmp_dir)

    File.write!(
      Path.join(tmp_dir, "config/config.exs"),
      "import Config\nconfig :demo, ash_domains: [Demo.Accounts]\n"
    )

    assert Hidra.Project.ash_domains?(tmp_dir)
  end

  test "to_map tem as chaves da saída JSON", %{tmp_dir: tmp_dir} do
    runner = runner(%{"format" => {"  * lib/a.ex\n", 1}})
    map = Check.run(root: project(tmp_dir), runner: runner) |> Check.to_map()

    assert map["status"] == "failed"
    assert [finding] = map["findings"]

    assert Map.keys(finding) |> Enum.sort() ==
             ~w(doc file fix line message rule severity why)

    assert JSON.encode!(map) |> JSON.decode!() == map
  end
end
