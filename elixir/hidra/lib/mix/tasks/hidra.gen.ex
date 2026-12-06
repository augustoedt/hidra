defmodule Mix.Tasks.Hidra.Gen do
  @shortdoc "Lista os geradores do Hidra"

  @moduledoc """
  Lista os geradores do Hidra com argumentos, flags, pré-condições e o que geram.

      mix hidra.gen --list
      mix hidra.gen --list --format json
      mix hidra.gen --questions --format json

  `--questions` lista o que perguntar ao usuário antes de gerar uma parte de negócio (um pedido
  genérico como "crie um blog"), com o efeito de cada resposta no plano (`Hidra.Questions`).

  Para encomendar vários de uma vez, escreva um plano e use `mix hidra.plan`.
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} =
      OptionParser.parse!(argv, strict: [list: :boolean, questions: :boolean, format: :string])

    cond do
      opts[:questions] ->
        questions(opts[:format])

      !opts[:list] ->
        Mix.raise("Use `mix hidra.gen --list` (ou `--list --format json`) para ver os geradores.")

      opts[:format] == "json" ->
        Mix.shell().info(
          Jason.encode!(%{generators: Hidra.Gen.list(Hidra.Modules.enabled(File.cwd!()))})
        )

      true ->
        Enum.each(Hidra.Gen.list(Hidra.Modules.enabled(File.cwd!())), &Mix.shell().info(line(&1)))
    end
  end

  defp questions("json"),
    do: Mix.shell().info(Jason.encode!(%{questions: Hidra.Questions.list()}))

  defp questions(_format) do
    Enum.each(Hidra.Questions.list(), fn question ->
      answers = Enum.map_join(question.answers, " / ", & &1.label)
      Mix.shell().info("[#{question.module}] #{question.text}\n  #{answers}")
    end)
  end

  defp line(gen) do
    args = Enum.map_join(gen.args, " ", &arg/1)
    flags = Enum.map_join(gen.flags, " ", & &1.name)
    "mix #{gen.task} #{args} #{flags}\n  #{gen.description}"
  end

  defp arg(%{required: true, name: name}), do: "#{name}"
  defp arg(%{name: name}), do: "[#{name}]"
end
