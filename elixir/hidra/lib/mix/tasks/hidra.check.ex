defmodule Mix.Tasks.Hidra.Check do
  @shortdoc "Roda todas as verificações do Hidra (format, compile, credo, codegen, test)"

  @moduledoc """
  Roda as verificações do projeto, da mais barata para a mais cara, e para na primeira que falhar.

      mix hidra.check                       # tudo, saída em texto
      mix hidra.check --format json         # saída para agentes
      mix hidra.check --changed             # só o que mudou desde a main
      mix hidra.check --changed --base dev  # outra branch base
      mix hidra.check --only format,credo   # só algumas etapas
      mix hidra.check --skip test

  Etapas, na ordem: #{Enum.join(Hidra.Check.steps(), ", ")}. A ordem e o que cada uma roda estão
  em `Hidra.Check`.

  Código de saída: `0` sem achados, `1` com achados. Nunca abre prompt.

  ## JSON

      {
        "status": "failed",
        "steps": [{"name": "format", "status": "passed", "detail": null}, ...],
        "findings": [
          {"rule": "ash/no-ash-in-web", "severity": "error", "file": "lib/x_web/live/a.ex",
           "line": 12, "message": "...", "why": "...", "fix": "...",
           "doc": "mix hidra.explain ash/no-ash-in-web"}
        ]
      }
  """

  use Mix.Task

  @requirements []
  @switches [format: :string, changed: :boolean, base: :string, only: :string, skip: :string]

  @impl Mix.Task
  def run(argv) do
    {opts, _args, invalid} = OptionParser.parse(argv, strict: @switches)

    if invalid != [] do
      Mix.raise("opção inválida: #{inspect(invalid)}. Veja `mix help hidra.check`.")
    end

    json? = opts[:format] == "json"

    result =
      Hidra.Check.run(
        files: changed_files(opts),
        only: split(opts[:only]),
        skip: split(opts[:skip]),
        ash?: Hidra.Project.ash_domains?(File.cwd!()),
        modules: Hidra.Modules.enabled(File.cwd!()),
        boundary?: boundary_compiler?(),
        on_step: if(json?, do: fn _ -> :ok end, else: &Mix.shell().info("==> " <> &1))
      )

    if json? do
      IO.puts(JSON.encode!(Hidra.Check.to_map(result)))
    else
      print_text(result)
    end

    if result.status == "failed", do: exit({:shutdown, 1})
  end

  defp changed_files(opts) do
    if opts[:changed] do
      case Hidra.Git.changed_files(opts[:base] || "main") do
        {:ok, files} -> files
        {:error, out} -> Mix.raise("--changed precisa de um repositório git: #{out}")
      end
    end
  end

  defp boundary_compiler?, do: :boundary in (Mix.Project.config()[:compilers] || [])

  defp split(nil), do: nil
  defp split(value), do: String.split(value, ",", trim: true)

  defp print_text(result) do
    Enum.each(result.findings, &Mix.shell().info(["\n", Hidra.Finding.to_text(&1)]))

    summary =
      Enum.map_join(result.steps, "  ", fn step -> "#{step.name}: #{step.status}" end)

    Mix.shell().info(["\n", summary])

    case result.findings do
      [] -> Mix.shell().info("hidra.check passou.")
      findings -> Mix.shell().error("hidra.check falhou com #{length(findings)} achado(s).")
    end
  end
end
