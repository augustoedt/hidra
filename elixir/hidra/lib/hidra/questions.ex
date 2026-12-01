defmodule Hidra.Questions do
  @moduledoc """
  Perguntas antes de gerar (fase 4b, etapa 8; ADR 0021): o que a IA pergunta ao usuário quando o
  pedido é genérico ("crie um blog"), antes de montar o `hidra.plan`. Quem pergunta é a IA, na
  conversa; os geradores continuam sem prompt.

  Cada módulo declara as perguntas dele (`Hidra.Module.questions/0`); o catálogo junta as dos
  módulos ligados (`mix hidra.gen --questions --format json`). Formato de uma pergunta:

      %{
        id: "api",
        module: :api,
        text: "Este recurso precisa aparecer na API (app, front ou outro sistema)?",
        why: "Sem --api, o resource fica só para a web e o admin.",
        type: "choice",                       # ou "text" (a resposta é livre)
        when: nil,                            # ou %{"outra_pergunta" => "valor"}
        answers: [
          %{value: "sim", label: "Sim", effect: %{resource_opts: %{"api" => true}}},
          %{value: "nao", label: "Não", effect: %{}}
        ]
      }

  Efeitos: `resource_opts` são opções do passo `resource` do plano; `steps` são passos a mais,
  com `"<Resource>"` no lugar do resource, `"<resposta>"` no lugar da resposta livre da própria
  pergunta e `"<resposta:id>"` no lugar da resposta de outra pergunta (o rótulo, por exemplo).
  """

  @type question :: map()

  @doc "Perguntas dos módulos ligados no projeto em `root` (padrão: o diretório atual)."
  @spec list(String.t()) :: [question()]
  def list(root \\ File.cwd!()) do
    enabled = Hidra.Modules.enabled(root)

    Hidra.Modules.loaded()
    |> Enum.filter(&(&1.name() in enabled and function_exported?(&1, :questions, 0)))
    |> Enum.flat_map(fn impl ->
      Enum.map(impl.questions(), &Map.put(&1, :module, impl.name()))
    end)
  end

  @doc """
  Problemas do catálogo: efeito com opção que o gerador não tem, passo de gerador que não existe,
  condição que cita pergunta desconhecida. Vazio quando tudo bate com os geradores carregados.
  """
  @spec problems([question()]) :: [String.t()]
  def problems(questions) do
    ids = MapSet.new(questions, & &1.id)

    Enum.flat_map(questions, fn question ->
      condition(question, ids) ++
        Enum.flat_map(question.answers, &answer_problems(question, &1))
    end)
  end

  defp condition(%{when: conditions, id: id}, ids) when is_map(conditions) do
    for {other, _value} <- conditions,
        not MapSet.member?(ids, other),
        do: "#{id}: a condição cita a pergunta #{other}, que não existe"
  end

  defp condition(_question, _ids), do: []

  defp answer_problems(question, answer) do
    effect = Map.get(answer, :effect, %{})

    opts_problems("resource", Map.get(effect, :resource_opts, %{}), question, answer) ++
      Enum.flat_map(Map.get(effect, :steps, []), fn step ->
        opts_problems(step["gen"], step["opts"] || %{}, question, answer)
      end)
  end

  defp opts_problems(gen_name, opts, question, answer) do
    case Hidra.Gen.fetch(gen_name) do
      {:ok, gen} ->
        keys = MapSet.new(gen.flags, &to_string(&1.key))

        for {key, _value} <- opts, not MapSet.member?(keys, key) do
          "#{question.id}/#{answer.value}: o gerador #{gen_name} não tem a opção #{key}"
        end

      :error ->
        ["#{question.id}/#{answer.value}: o gerador #{gen_name} não existe"]
    end
  end
end
