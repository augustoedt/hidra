defmodule Mix.Tasks.Hidra.Explain do
  @shortdoc "Explica uma regra do Hidra, com exemplo errado e certo"

  @moduledoc """
  Imprime a explicação completa de uma regra. Funciona offline.

      mix hidra.explain ash/no-ash-in-web
      mix hidra.explain --list          # regras dos módulos ligados no projeto
      mix hidra.explain --list --all    # todas as regras, com o módulo de cada uma
      mix hidra.explain ash/no-ash-in-web --format json

  Id desconhecido sai com código `1` e sugere ids parecidos.
  """

  use Mix.Task

  alias Hidra.Rule

  @requirements []
  @switches [list: :boolean, all: :boolean, format: :string]

  @impl Mix.Task
  def run(argv) do
    {opts, args, _invalid} = OptionParser.parse(argv, strict: @switches)
    json? = opts[:format] == "json"

    cond do
      opts[:list] -> list(rules(opts[:all]), json?)
      match?([_], args) -> explain(hd(args), json?)
      true -> Mix.raise("uso: mix hidra.explain <regra> | --list")
    end
  end

  # Sem `--all`, só as regras dos módulos ligados (`config :hidra, :modules`, ADR 0021).
  defp rules(true), do: Hidra.Rules.all()
  defp rules(_all), do: Hidra.Rules.for_modules(Hidra.Modules.enabled(File.cwd!()))

  defp list(rules, true) do
    IO.puts(
      JSON.encode!(
        Enum.map(rules, &%{"id" => &1.id, "message" => &1.message, "module" => &1.module})
      )
    )
  end

  defp list(rules, false) do
    Enum.each(
      rules,
      &Mix.shell().info(
        "#{String.pad_trailing(&1.id, 32)} #{String.pad_trailing(to_string(&1.module), 6)} #{&1.message}"
      )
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
