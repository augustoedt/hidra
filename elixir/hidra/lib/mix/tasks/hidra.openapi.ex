defmodule Mix.Tasks.Hidra.Openapi do
  @shortdoc "Grava ou confere o contrato da API (priv/openapi.json)"

  @moduledoc """
  Grava o contrato OpenAPI do AshJsonApi em `priv/openapi.json`, que é commitado e lido pelo front.

      mix hidra.openapi                     # grava; imprime {"ok":true,"file":...,"operations":N}
      mix hidra.openapi --check             # sai com 1 se o arquivo está desatualizado ou falta
      mix hidra.openapi --router MeuAppWeb.AshJsonApiRouter --output priv/openapi.json

  Usa o `spec/0` do router (`use AshJsonApi.Router`), com o título, a versão e o
  `modify_open_api` que o router declara. Com mais de um router, `--router` escolhe. Precisa de
  `open_api_spex` nas dependências.

  Regra: `api/contract-versioned` (`mix hidra.explain api/contract-versioned`).
  """

  use Mix.Task

  alias Hidra.{Finding, OpenApi}

  @impl Mix.Task
  def run(argv) do
    {opts, _rest} =
      OptionParser.parse!(argv, strict: [router: :string, output: :string, check: :boolean])

    Mix.Task.run("compile")
    Mix.Task.run("app.config")

    output = opts[:output] || "priv/openapi.json"

    with {:ok, router} <- router(opts[:router]),
         :ok <- spex() do
      json = OpenApi.generate(router)
      if opts[:check], do: check(json, output), else: write(json, output)
    else
      {:error, message} -> fail([Finding.from_rule("check/openapi-config", message: message)])
    end
  end

  defp router(nil) do
    case OpenApi.routers(Mix.Project.config()[:app]) do
      [router] ->
        {:ok, router}

      [] ->
        {:error,
         "Nenhum router do AshJsonApi no app. Rode `mix igniter.install ash_json_api` ou informe --router."}

      routers ->
        {:error,
         "Mais de um router do AshJsonApi: #{Enum.map_join(routers, ", ", &inspect/1)}. Escolha com --router."}
    end
  end

  defp router(name) do
    module = Module.concat([name])

    if Code.ensure_loaded?(module) and function_exported?(module, :spec, 0),
      do: {:ok, module},
      else: {:error, "#{name} não é um router do AshJsonApi com spec/0 (falta open_api_spex?)."}
  end

  defp spex do
    if Code.ensure_loaded?(OpenApiSpex.OpenApi),
      do: :ok,
      else:
        {:error,
         ~s(Falta a dependência open_api_spex: acrescente {:open_api_spex, "~> 3.16"} ao mix.exs.)}
  end

  defp write(json, output) do
    File.mkdir_p!(Path.dirname(output))
    File.write!(output, json)

    Mix.shell().info(
      Jason.encode!(%{ok: true, file: output, operations: OpenApi.operations(json)})
    )
  end

  defp check(json, output) do
    case File.read(output) do
      {:ok, ^json} ->
        Mix.shell().info(
          Jason.encode!(%{ok: true, file: output, operations: OpenApi.operations(json)})
        )

      {:ok, _old} ->
        fail([
          Finding.from_rule("api/contract-versioned",
            file: output,
            detail: "o contrato gerado difere do arquivo"
          )
        ])

      {:error, _} ->
        fail([
          Finding.from_rule("api/contract-versioned",
            file: output,
            detail: "o arquivo não existe"
          )
        ])
    end
  end

  defp fail(findings) do
    Mix.shell().error(
      Jason.encode!(%{ok: false, findings: Enum.map(findings, &Finding.to_map/1)})
    )

    exit({:shutdown, 1})
  end
end
