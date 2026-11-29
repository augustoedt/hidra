defmodule Mix.Tasks.Hidra.Info do
  @shortdoc "Mostra o estado do projeto: resources, actions e a permissão de cada uma"

  @moduledoc """
  Mostra o estado do projeto, para o agente consultar antes de abrir arquivos.

      mix hidra.info                          # resumo em texto, uma linha por action
      mix hidra.info --format json            # resumo compacto em JSON (o uso normal do agente)
      mix hidra.info --format json --resource User
      mix hidra.info --format json --full     # Ash.Info.Manifest completo, para geradores

  O resumo JSON traz realms, catálogo de permissões, `unused_permissions` e, por resource, campos,
  relacionamentos e actions com a permissão de cada uma (ou `"public": true`). Ver
  `Hidra.Manifest.summary/2`.

  `--full` devolve `{"hidra": ..., "manifest": ...}`, com o manifest do Ash (o mesmo do
  `mix ash.manifest.dump`) e `custom.hidra` em cada action. É grande: inclui o catálogo de
  operadores de filtro.

  Compila o projeto antes de ler. Nunca abre prompt. Sai com `1` e uma mensagem com o que fazer se
  o manifest não puder ser gerado.
  """

  use Mix.Task

  @requirements ["compile", "loadpaths"]
  @switches [format: :string, full: :boolean, resource: :string]

  @impl Mix.Task
  def run(argv) do
    {opts, _args, _invalid} = OptionParser.parse(argv, strict: @switches)
    app = Mix.Project.config()[:app]

    case Hidra.Manifest.generate(app) do
      {:ok, manifest} ->
        print(manifest, opts)

      {:error, error} ->
        Mix.shell().error(
          "Não foi possível gerar o manifest de #{inspect(app)}: #{inspect(error)}. " <>
            "Como corrigir: rode `mix compile --warnings-as-errors` e corrija os erros; " <>
            "confira `config #{inspect(app)}, ash_domains: [...]`."
        )

        exit({:shutdown, 1})
    end
  end

  defp print(manifest, opts) do
    cond do
      opts[:format] == "json" and opts[:full] ->
        problems = Hidra.Manifest.problems(manifest)

        IO.puts(
          JSON.encode!(%{
            "hidra" => %{
              "realms" => Application.get_env(:hidra, :realms, []),
              "permission_catalog" => Hidra.Manifest.catalog(),
              "unused_permissions" => Map.get(problems, :unused_permissions, [])
            },
            "manifest" => Hidra.Manifest.to_json_map(manifest)
          })
        )

      opts[:format] == "json" ->
        IO.puts(JSON.encode!(Hidra.Manifest.summary(manifest, opts[:resource])))

      true ->
        Mix.shell().info(text(manifest, Hidra.Manifest.problems(manifest)))
    end
  end

  defp text(%{entrypoints: []}, _problems) do
    app = Mix.Project.config()[:app]

    "Nenhuma action encontrada. Confira `config #{inspect(app)}, ash_domains: [...]` no config/config.exs."
  end

  defp text(manifest, problems) do
    lines =
      for entrypoint <- manifest.entrypoints do
        "#{inspect(entrypoint.resource)}.#{entrypoint.action.name} (#{entrypoint.action.type}): " <>
          describe(entrypoint.action.custom[:hidra])
      end

    unused =
      case Map.get(problems, :unused_permissions, []) do
        [] -> []
        list -> ["", "Permissões do catálogo sem uso: " <> Enum.map_join(list, ", ", &inspect/1)]
      end

    Enum.join(lines ++ unused, "\n")
  end

  defp describe(%{own?: true, permission: p}), do: "permissão #{p} ou próprio ator"
  defp describe(%{own?: true}), do: "só o próprio ator"
  defp describe(%{permission: nil}), do: "sem permissão declarada"
  defp describe(%{permission: p}), do: "permissão #{p}"
  defp describe(%{public?: true}), do: "pública"
  defp describe(%{internal?: true}), do: "interna (só por bypass: login ou ator de sistema)"
  defp describe(nil), do: "fora do RBAC do Hidra"
end
