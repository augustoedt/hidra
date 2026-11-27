defmodule Mix.Tasks.Hidra.Hook do
  @shortdoc "Hook de agente: verifica o arquivo que o agente acabou de editar"

  @moduledoc """
  Recebe o evento do agente pela entrada padrão e roda as regras Credo do Hidra só no arquivo
  editado. Sem achados, sai com `0` sem imprimir nada. Com achados, imprime as quatro partes de
  cada um na saída de erro e sai com `2`, o código que faz o Claude Code devolver a mensagem ao
  agente.

      mix hidra.hook claude

  Configuração no Claude Code (`.claude/settings.json` na raiz do monorepo):

      {
        "hooks": {
          "PostToolUse": [
            {
              "matcher": "Edit|Write",
              "hooks": [{"type": "command", "command": "cd api && mix hidra.hook claude"}]
            }
          ]
        }
      }

  Arquivos que não são Elixir, ou que estão fora do projeto, são ignorados.
  """

  use Mix.Task

  @requirements []
  @elixir_ext ~w(.ex .exs .heex)

  @impl Mix.Task
  def run(["claude"]) do
    with {:ok, file} <- edited_file(IO.read(:stdio, :eof)),
         {:ok, relative} <- inside_project(file) do
      result = Hidra.Check.run(only: ["credo"], files: [relative])

      if result.status == "failed" do
        result.findings
        |> Enum.map_join("\n\n", &Hidra.Finding.to_text/1)
        |> then(&IO.puts(:stderr, &1))

        exit({:shutdown, 2})
      end
    end

    :ok
  end

  def run(_argv), do: Mix.raise("uso: mix hidra.hook claude (evento JSON na entrada padrão)")

  defp edited_file(input) when is_binary(input) do
    case JSON.decode(input) do
      {:ok, %{"tool_input" => %{"file_path" => file}}} when is_binary(file) ->
        if Path.extname(file) in @elixir_ext, do: {:ok, file}, else: :ignore

      _ ->
        :ignore
    end
  end

  defp edited_file(_eof), do: :ignore

  defp inside_project(file) do
    cwd = File.cwd!()
    expanded = Path.expand(file, cwd)
    relative = Path.relative_to(expanded, cwd)

    if relative != expanded and File.regular?(expanded), do: {:ok, relative}, else: :ignore
  end
end
