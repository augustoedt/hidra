defmodule Mix.Tasks.Hidra.CoreTest do
  @moduledoc "O núcleo sozinho (sem os pacotes de módulos): instalação, geradores e plano."
  use ExUnit.Case, async: false

  import Igniter.Test

  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    def project, do: [app: :test, version: "0.1.0", elixir: "~> 1.18", deps: deps()]

    defp deps do
      [
        {:ash, "~> 3.0"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  defp project do
    test_project(files: %{"mix.exs" => @mix_exs})
    |> Igniter.compose_task("hidra.install", ["--yes"])
    |> apply_igniter!()
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  test "hidra.install só com o núcleo: credo, formatter e nenhum módulo" do
    igniter =
      Igniter.compose_task(test_project(files: %{"mix.exs" => @mix_exs}), "hidra.install", [
        "--yes"
      ])

    assert igniter.issues == []
    refute Enum.any?(Rewrite.sources(igniter.rewrite), &String.contains?(&1.path, "accounts"))
    assert content(igniter, ".credo.exs") =~ "Hidra.Credo"
  end

  test "pedir um módulo sem o pacote diz qual pacote acrescentar" do
    igniter =
      Igniter.compose_task(test_project(files: %{"mix.exs" => @mix_exs}), "hidra.install", [
        "--with",
        "audit",
        "--yes"
      ])

    assert igniter.issues == []

    missing =
      Igniter.compose_task(test_project(files: %{"mix.exs" => @mix_exs}), "hidra.install", [
        "--with",
        "rbac",
        "--yes"
      ])

    assert [issue] = missing.issues
    assert issue =~ "O módulo rbac é do pacote hidra_rbac"
    assert issue =~ ~s({:hidra_rbac, github: "augustoedt/hidra", sparse: "elixir/hidra_rbac"})
  end

  test "hidra.gen.resource sem rbac: policy Ash comum e teste por ator" do
    igniter =
      Igniter.compose_task(project(), "hidra.gen.resource", [
        "Notes.Note",
        "--attrs",
        "body:string"
      ])

    assert igniter.issues == []
    resource = content(igniter, "lib/test/notes/note.ex") |> String.replace(~r/[\s()]/, "")
    assert resource =~ "Ash.Policy.Authorizer"
    assert resource =~ "authorize_ifactor_present"
    assert content(igniter, "test/test/notes/note_test.exs") =~ "sem ator não cria"
    # Domain novo nasce com Hidra.Domain (as regras de domain rodam nele).
    assert content(igniter, "lib/test/notes.ex") =~ "Hidra.Domain"
    # Código gerado passa no Credo estrito do projeto: domain e resource com @moduledoc.
    assert content(igniter, "lib/test/notes.ex") =~
             ~s(@moduledoc "Domain Notes: resources e code interface.")

    assert content(igniter, "lib/test/notes/note.ex") =~
             ~s|@moduledoc "Resource Note (gerado pelo hidra.gen.resource)."|
  end

  @api_mix_exs String.replace(
                 @mix_exs,
                 ~s({:ash, "~> 3.0"},),
                 ~s({:ash, "~> 3.0"},\n        {:ash_json_api, "~> 1.7"},)
               )

  test "--api expõe o resource: extensão, tipo, rotas no domain e o teste das rotas" do
    igniter =
      test_project(files: %{"mix.exs" => @api_mix_exs})
      |> Igniter.compose_task("hidra.install", ["--with", "api", "--yes"])
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.resource", [
        "Notes.Note",
        "--attrs",
        "body:string",
        "--api"
      ])

    assert igniter.issues == []
    resource = content(igniter, "lib/test/notes/note.ex") |> String.replace(~r/[\s()]/, "")
    assert resource =~ "AshJsonApi.Resource"
    assert resource =~ ~s(json_apidotype"note")

    domain = content(igniter, "lib/test/notes.ex") |> String.replace(~r/[\s()]/, "")

    assert domain =~
             ~s(base_route"/notes",Test.Notes.Notedoindex:readget:readpost:createpatch:updatedelete:destroyend)

    test = content(igniter, "test/test/notes/note_test.exs")
    assert test =~ "rotas JSON:API"
    assert test =~ ~s(AshJsonApi.Test.post(Test.Notes, "/notes")

    # Rodar de novo não duplica a rota.
    again =
      igniter
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.resource", ["Notes.Note", "--api"])

    assert again
           |> content("lib/test/notes.ex")
           |> String.split(~s(base_route "/notes"))
           |> length() == 2
  end

  test "--api sem o módulo api diz o que instalar" do
    assert [issue] =
             Igniter.compose_task(project(), "hidra.gen.resource", ["Notes.Note", "--api"]).issues

    assert issue =~ "mix igniter.install ash_json_api"
  end

  test "catálogo sem os pacotes de módulos: domain, resource, action, integration, audit e attachment" do
    assert Enum.map(Hidra.Gen.list(), & &1.name) ==
             ~w(domain resource action integration audit attachment)
  end

  test "plano: gerador desconhecido é recusado com a lista dos que existem" do
    assert {:error, [problem]} = Hidra.Gen.step_argv(%{"gen" => "permission", "args" => ["x"]})
    assert problem =~ "gerador \"permission\" não existe"
  end
end
