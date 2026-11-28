defmodule Mix.Tasks.Hidra.Gen do
  @shortdoc "Lista os geradores do Hidra"

  @moduledoc """
  Lista os geradores do Hidra com argumentos, flags, pré-condições e o que geram.

      mix hidra.gen --list
      mix hidra.gen --list --format json

  Para encomendar vários de uma vez, escreva um plano e use `mix hidra.plan`.
  """

  use Mix.Task

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} = OptionParser.parse!(argv, strict: [list: :boolean, format: :string])

    cond do
      !opts[:list] ->
        Mix.raise("Use `mix hidra.gen --list` (ou `--list --format json`) para ver os geradores.")

      opts[:format] == "json" ->
        Mix.shell().info(Jason.encode!(%{generators: Hidra.Gen.list()}))

      true ->
        Enum.each(Hidra.Gen.list(), &Mix.shell().info(line(&1)))
    end
  end

  defp line(gen) do
    args = Enum.map_join(gen.args, " ", &arg/1)
    flags = Enum.map_join(gen.flags, " ", & &1.name)
    "mix #{gen.task} #{args} #{flags}\n  #{gen.description}"
  end

  defp arg(%{required: true, name: name}), do: "#{name}"
  defp arg(%{name: name}), do: "[#{name}]"
end
