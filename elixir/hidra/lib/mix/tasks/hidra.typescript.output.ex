defmodule Mix.Tasks.Hidra.Typescript.Output do
  @shortdoc "Mostra ou troca para onde o mix ash_typescript.codegen escreve o cliente TypeScript"

  @moduledoc """
  Destino do cliente TypeScript do módulo `typescript` (`ash_typescript`): o
  `mix ash_typescript.codegen` escreve `ash_rpc.ts`, os tipos e os schemas zod ali.

      mix hidra.typescript.output                          # mostra o destino atual
      mix hidra.typescript.output ../meu-app/src/lib/ash   # um app próprio, em outro repositório
      mix hidra.typescript.output priv/typescript          # de volta ao padrão

  Aceita uma pasta (o arquivo é `ash_rpc.ts` dentro dela) ou o caminho de um `.ts`, relativo ao
  projeto. Troca o `output_file` do `config :ash_typescript` em `config/config.exs` (o mesmo passo
  que o `mix hidra.gen.web` faz para o front gerado) e termina com uma linha JSON:
  `{"ok":true,"output_file":"...","changed":true|false}`. Depois, rode o `mix ash_typescript.codegen`.
  O destino precisa ter `zod`, `phoenix` e `@types/phoenix` para o TypeScript compilar.
  """

  use Mix.Task

  @config "config/config.exs"
  @pattern ~r/(output_file:\s*)"([^"]*)"/

  @impl Mix.Task
  def run(argv) do
    {_opts, args} = OptionParser.parse!(argv, strict: [])
    source = read_config!()

    current =
      case Regex.run(@pattern, source, capture: :all_but_first) do
        [_key, path] ->
          path

        nil ->
          Mix.raise(
            "#{@config} não tem `output_file` do ash_typescript: rode `mix hidra.typescript.install --yes`."
          )
      end

    case args do
      [] -> report(current, false)
      [path] -> set(source, current, target(path))
      _ -> Mix.raise("Uso: mix hidra.typescript.output [pasta ou arquivo .ts]")
    end
  end

  defp read_config! do
    case File.read(@config) do
      {:ok, source} -> source
      {:error, _} -> Mix.raise("Rode dentro do projeto Phoenix (#{@config} não encontrado).")
    end
  end

  defp target(path),
    do: if(String.ends_with?(path, ".ts"), do: path, else: Path.join(path, "ash_rpc.ts"))

  defp set(_source, current, current), do: report(current, false)

  defp set(source, _current, target) do
    File.write!(@config, Regex.replace(@pattern, source, ~s(\\1"#{target}"), global: false))
    report(target, true)
  end

  defp report(path, changed?),
    do: Mix.shell().info(JSON.encode!(%{ok: true, output_file: path, changed: changed?}))
end
