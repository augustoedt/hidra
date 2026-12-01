defmodule Hidra.QuestionsTest do
  use ExUnit.Case, async: false

  alias Hidra.Questions

  defp all, do: Enum.flat_map(Hidra.Modules.loaded(), &questions/1)

  defp questions(impl),
    do: if(function_exported?(impl, :questions, 0), do: impl.questions(), else: [])

  test "todo efeito das perguntas do núcleo existe nos geradores" do
    assert Questions.problems(all()) == []
  end

  test "efeito com opção ou gerador inexistente é apontado" do
    broken = [
      %{
        id: "x",
        text: "?",
        why: "",
        type: "choice",
        when: %{"nao_existe" => "sim"},
        answers: [
          %{value: "a", label: "A", effect: %{resource_opts: %{"nao_tem" => true}}},
          %{value: "b", label: "B", effect: %{steps: [%{"gen" => "fantasma", "args" => []}]}}
        ]
      }
    ]

    problems = Questions.problems(broken)
    assert Enum.any?(problems, &(&1 =~ "x: a condição cita a pergunta nao_existe"))
    assert Enum.any?(problems, &(&1 =~ "x/a: o gerador resource não tem a opção nao_tem"))
    assert Enum.any?(problems, &(&1 =~ "x/b: o gerador fantasma não existe"))
  end

  test "as respostas viram passos que o hidra.plan aceita" do
    resource = %{
      "gen" => "resource",
      "args" => ["Blog.Post"],
      "opts" => %{"attrs" => "title:string"}
    }

    effects =
      for question <- all(),
          answer = Enum.find(question.answers, &(&1.value == "sim")),
          answer,
          do: answer.effect

    resource =
      Enum.reduce(effects, resource, fn effect, step ->
        Map.update!(step, "opts", &Map.merge(&1, Map.get(effect, :resource_opts, %{})))
      end)

    extra =
      for effect <- effects,
          step <- Map.get(effect, :steps, []),
          do: %{
            step
            | "args" => Enum.map(step["args"], &String.replace(&1, "<Resource>", "Blog.Post"))
          }

    for step <- [resource | extra] do
      assert {:ok, _task, argv} = Hidra.Gen.step_argv(step), inspect(step)
      assert is_list(argv)
    end

    assert "--api" in elem(Hidra.Gen.step_argv(resource), 2)
  end

  test "mix hidra.gen --questions --format json lista as perguntas dos módulos ligados" do
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    Mix.Tasks.Hidra.Gen.run(["--questions", "--format", "json"])
    assert_received {:mix_shell, :info, [json]}
    assert %{"questions" => questions} = Jason.decode!(json)
    assert Enum.any?(questions, &(&1["id"] == "api" and &1["module"] == "api"))
  end
end
