defmodule Hidra.Domain.Verifier do
  @moduledoc """
  Funções comuns dos verifiers de `Hidra.Domain`: o erro no formato de quatro partes, a
  lista de resources do domain e as rotas JSON:API.
  """

  # AshJsonApi é dependência opcional; as chamadas só acontecem quando ele está carregado.
  @compile {:no_warn_undefined, [AshJsonApi.Domain.Info]}

  alias Hidra.Rule
  alias Spark.Dsl.Entity
  alias Spark.Dsl.Verifier
  alias Spark.Error.DslError

  @doc "Erro de DSL de uma regra do catálogo, com o detalhe do caso e a localização no fonte."
  @spec error(String.t(), map(), String.t(), list(), term()) :: DslError.t()
  def error(rule_id, dsl, detail, path, location \\ nil) do
    rule = Hidra.Rules.fetch!(rule_id)

    DslError.exception(
      module: Verifier.get_persisted(dsl, :module),
      path: path,
      location: location,
      message:
        "[#{rule.id}] #{detail}: #{rule.message} Por quê: #{rule.why} " <>
          "Como corrigir: #{rule.fix} Ver: #{Rule.doc(rule)}"
    )
  end

  @doc "Converte a lista de erros no retorno esperado por um verifier."
  @spec result([DslError.t()]) :: :ok | {:error, [DslError.t()]}
  def result([]), do: :ok
  def result(errors), do: {:error, errors}

  @doc "Resources do domain."
  @spec resources(map()) :: [module()]
  def resources(dsl), do: Ash.Domain.Info.resources(dsl)

  @doc "Se o AshJsonApi está disponível."
  @spec json_api?() :: boolean()
  def json_api?, do: Code.ensure_loaded?(AshJsonApi.Domain.Info)

  @doc "Rotas JSON:API declaradas no domain (vazio sem AshJsonApi)."
  @spec domain_routes(map()) :: [struct()]
  def domain_routes(dsl) do
    if json_api?(), do: AshJsonApi.Domain.Info.routes(dsl), else: []
  end

  @doc "Action usada por uma rota: a declarada ou a primária do tipo."
  @spec route_action(struct()) :: struct() | nil
  def route_action(route) do
    if route.action do
      Ash.Resource.Info.action(route.resource, route.action)
    else
      route.action_type && Ash.Resource.Info.primary_action(route.resource, route.action_type)
    end
  end

  @doc "Descrição curta de uma rota para o detalhe do erro."
  @spec describe_route(struct()) :: String.t()
  def describe_route(route) do
    "#{inspect(route.resource)}, rota #{route.type} #{inspect(route.action)}"
  end

  @doc "Localização de uma entidade da DSL (rota, action, atributo), quando o Spark a guarda."
  @spec anno(struct()) :: term()
  def anno(entity), do: Entity.anno(entity)
end
