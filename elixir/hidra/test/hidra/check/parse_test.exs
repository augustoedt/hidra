defmodule Hidra.Check.ParseTest do
  use ExUnit.Case, async: true

  alias Hidra.Check.Parse

  test "format lista os arquivos não formatados" do
    out = """
    ** (Mix) mix format failed due to --check-formatted.
    The following files are not formatted:

      * lib/a.ex
      * test/b_test.exs
    """

    assert [%{file: "lib/a.ex"}, %{file: "test/b_test.exs"}] = Parse.format(out)
  end

  test "format entende o caminho absoluto com cor do Elixir 1.18" do
    out =
      "** (Mix) mix format failed due to --check-formatted.\nThe following files are not formatted:\n\n" <>
        "\e[1m\e[31m/proj/lib/a.ex\n\e[0m\n       |\n 5    -|    [app: :demo]\n"

    assert [%{file: "lib/a.ex"}] = Parse.format(out, "/proj")
  end

  test "compile pega o aviso e o arquivo:linha do Elixir 1.18" do
    out = """
        warning: variable "x" is unused
        │
     12 │   def a(x), do: 1
        │         ~
        │
        └─ lib/meu_app/a.ex:12:9: MeuApp.A.a/1

    Compilation failed due to warnings while using the --warnings-as-errors option
    """

    assert [finding] = Parse.compile(out)
    assert finding.rule == "check/compile"
    assert finding.file == "lib/meu_app/a.ex"
    assert finding.line == 12
    assert finding.message == ~s|Compilação: variable "x" is unused|
  end

  test "compile pega CompileError" do
    out = "** (CompileError) lib/a.ex:3: undefined function foo/0\n"
    assert [%{file: "lib/a.ex", line: 3}] = Parse.compile(out)
  end

  test "compile mapeia o erro de verifier do Hidra para a regra" do
    out = """
        warning: ** (Spark.Error.DslError) [Demo.Accounts]
        json_api -> routes -> index -> list defined in lib/demo/accounts.ex:15::
          [api/index-paginated] Demo.Accounts.User, rota index :list usa uma read sem pagination: Rota `index` sem paginação. Por quê: x Como corrigir: y Ver: mix hidra.explain api/index-paginated
            (spark 2.7.10) lib/spark/dsl.ex:708: anonymous fn/5 in Spark.Dsl.__verify_spark_dsl__/6

        │
     15 │         index :list
        │         ~~~~~~~~~~~
        │
        └─ lib/demo/accounts.ex:15: (file)

    Compilation failed due to warnings while using the --warnings-as-errors option
    """

    assert [finding] = Parse.compile(out)
    assert finding.rule == "api/index-paginated"
    assert {finding.file, finding.line} == {"lib/demo/accounts.ex", 15}
    assert finding.message =~ "Demo.Accounts.User, rota index :list usa uma read sem pagination"
    assert finding.doc == "mix hidra.explain api/index-paginated"
  end

  test "compile mapeia o aviso do Boundary para boundary/forbidden-reference" do
    out = """
    Compiling 5 files (.ex)

    warning: forbidden reference to Demo.Accounts.User
      (references from DemoWeb to Demo.Accounts are not allowed)
      See https://hexdocs.pm/boundary/Mix.Tasks.Compile.Boundary.html for details.
      lib/demo_web/user_live.ex:4

    """

    assert [finding] = Parse.compile(out)
    assert finding.rule == "boundary/forbidden-reference"
    assert {finding.file, finding.line} == {"lib/demo_web/user_live.ex", 4}
    assert finding.message =~ "Demo.Accounts.User"
  end

  test "compile sem localização devolve o final da saída" do
    assert [%{file: nil, detail: "boom"}] = Parse.compile("boom\n")
  end

  test "credo usa o catálogo para regras do Hidra e credo/<Check> para as nativas" do
    out = """
    Compiling 1 file (.ex)
    {
      "issues": [
        {"check": "Hidra.Credo.Check.NoAshInWeb", "filename": "lib/x_web/a.ex", "line_no": 4,
         "message": "[ash/no-ash-in-web] A web não chama Ash direto."},
        {"check": "Credo.Check.Readability.ModuleDoc", "filename": "lib/x.ex", "line_no": 1,
         "message": "Modules should have a @moduledoc tag."}
      ]
    }
    """

    assert {:ok, [hidra, native]} = Parse.credo(out)
    assert hidra.rule == "ash/no-ash-in-web"
    assert hidra.fix =~ "code interface"
    assert hidra.doc == "mix hidra.explain ash/no-ash-in-web"
    assert native.rule == "credo/ModuleDoc"
    assert native.doc == "mix credo explain lib/x.ex:1"
  end

  test "credo sem JSON é erro" do
    assert {:error, "** (Mix) boom"} = Parse.credo("** (Mix) boom")
  end

  test "test pega nome, arquivo e linha de cada falha" do
    out = """
      1) test cria usuário (MeuApp.AccountsTest)
         test/meu_app/accounts_test.exs:23
         Assertion with == failed
    """

    assert [finding] = Parse.test(out)
    assert finding.file == "test/meu_app/accounts_test.exs"
    assert finding.line == 23
    assert finding.message == "Teste falhando: test cria usuário (MeuApp.AccountsTest)"
  end
end
