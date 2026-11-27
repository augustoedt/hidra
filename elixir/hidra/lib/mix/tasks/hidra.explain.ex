defmodule Mix.Tasks.Hidra.Explain do
  @shortdoc "Explica uma regra do Hidra, com exemplo errado e certo"

  @moduledoc """
  Imprime a explicação completa de uma regra. Funciona offline.

      mix hidra.explain ash/no-ash-in-web
      mix hidra.explain --list
      mix hidra.explain ash/no-ash-in-web --format json

  Id desconhecido sai com código `1` e sugere ids parecidos.
  """

  use Mix.Task

  alias Hidra.Rule

  @requirements []
  @switches [list: :boolean, format: :string]

  @impl Mix.Task
  def run(argv) do
    {opts, args, _invalid} = OptionParser.parse(argv, strict: @switches)
    json? = opts[:format] == "json"

    cond do
      opts[:list] -> list(json?)
      match?([_], args) -> explain(hd(args), json?)
      true -> Mix.raise("uso: mix hidra.explain <regra> | --list")
    end
  end

  defp list(true) do
    IO.puts(JSON.encode!(Enum.map(Hidra.Rules.all(), &%{"id" => &1.id, "message" => &1.message})))
  end

  defp list(false) do
    Enum.each(
      Hidra.Rules.all(),
      &Mix.shell().info("#{String.pad_trailing(&1.id, 32)} #{&1.message}")
    )
  end

  defp explain(id, json?) do
    case Hidra.Rules.fetch(id) do
      {:ok, rule} when json? ->
        IO.puts(JSON.encode!(rule |> Map.from_struct() |> Map.put(:doc, Rule.doc(rule))))

      {:ok, rule} ->
        Mix.shell().info(text(rule))

      :error ->
        suggestions =
          case Hidra.Rules.similar(id) do
            [] -> "Veja `mix hidra.explain --list`."
            ids -> "Você quis dizer: " <> Enum.join(ids, ", ") <> "?"
          end

        Mix.shell().error("Regra desconhecida: #{id}. " <> suggestions)
        exit({:shutdown, 1})
    end
  end

  defp refs([]), do: []
  defp refs(refs), do: ["", "Documentação (em deps/):" | Enum.map(refs, &("  " <> &1))]

  defp text(rule) do
    [
      "# #{rule.id}",
      "",
      rule.message,
      "",
      "Por quê: " <> rule.why,
      "",
      "Como corrigir: " <> rule.fix,
      "",
      "Mecanismo: " <> rule.mechanism,
      "Origem: " <> rule.origin
    ]
    |> Kernel.++(refs(rule.refs))
    |> Kernel.++(example("Errado", rule.bad))
    |> Kernel.++(example("Certo", rule.good))
    |> Enum.join("\n")
  end

  defp example(_label, nil), do: []
  defp example(label, code), do: ["", "## #{label}", "", indent(code)]

  defp indent(code),
    do:
      code |> String.trim_trailing() |> String.split("\n") |> Enum.map_join("\n", &("    " <> &1))
end
