defmodule Hidra.OpenApi do
  @moduledoc """
  Contrato da API versionado (`docs/spec/03-api.md`, seção Contrato versionado).

  Gera o `priv/openapi.json` a partir do `spec/0` do router do AshJsonApi (`use AshJsonApi.Router`),
  sem servidor rodando. O JSON sai com as chaves em ordem e indentado, para o `git diff` mostrar só
  o que mudou no contrato.
  """

  @compile {:no_warn_undefined, [OpenApiSpex.OpenApi]}

  @doc "Routers do AshJsonApi entre os módulos do app (os que definem `domains/0` e `spec/0`)."
  @spec routers(atom()) :: [module()]
  def routers(app) do
    case :application.get_key(app, :modules) do
      {:ok, modules} -> modules |> Enum.filter(&router?/1) |> Enum.sort()
      :undefined -> []
    end
  end

  defp router?(module) do
    Code.ensure_loaded?(module) and function_exported?(module, :domains, 0) and
      function_exported?(module, :spec, 0) and function_exported?(module, :formatted_routes, 1)
  end

  @doc "O contrato do router, como texto JSON estável (chaves ordenadas, termina com nova linha)."
  @spec generate(module()) :: String.t()
  def generate(router) do
    router.spec()
    |> OpenApiSpex.OpenApi.to_map()
    |> ordered()
    |> Jason.encode!(pretty: true)
    |> Kernel.<>("\n")
  end

  defp ordered(map) when is_map(map) and not is_struct(map) do
    map
    |> Enum.map(fn {key, value} -> {to_string(key), ordered(value)} end)
    |> Enum.sort_by(&elem(&1, 0))
    |> Jason.OrderedObject.new()
  end

  defp ordered(list) when is_list(list), do: Enum.map(list, &ordered/1)
  defp ordered(value), do: value

  @doc "Quantas rotas (pares caminho e método) o contrato tem."
  @spec operations(String.t()) :: non_neg_integer()
  def operations(json) do
    json
    |> Jason.decode!()
    |> Map.get("paths", %{})
    |> Enum.map(fn {_path, ops} -> map_size(ops) end)
    |> Enum.sum()
  end
end
