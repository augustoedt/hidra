defmodule Hidra.Domain do
  @moduledoc """
  Extensão de domain com os verifiers das regras `api/*` do Hidra.

      use Ash.Domain, extensions: [AshJsonApi.Domain, Hidra.Domain]

  Não acrescenta DSL: só verifica, depois da compilação, o domain e os resources dele. Os
  verifiers do Spark rodam no `@after_verify`, então podem ler os resources sem criar
  dependência de compilação; os erros aparecem como avisos de compilação e fazem o
  `mix compile --warnings-as-errors` (etapa `compile` do `hidra.check`) falhar.

  As regras que dependem do AshJsonApi só rodam quando ele está instalado.

  Documentação seguida: `spark/lib/spark/dsl/verifier.ex`,
  `ash/documentation/topics/advanced/writing-extensions.md`,
  `ash_json_api/documentation/topics/routing.md`.
  """

  use Spark.Dsl.Extension,
    verifiers: [
      Hidra.Domain.Verifiers.RoutesInDomain,
      Hidra.Domain.Verifiers.IndexPaginated,
      Hidra.Domain.Verifiers.NoAggregatesInBulkRoutes,
      Hidra.Domain.Verifiers.AuthorizerRequired,
      Hidra.Domain.Verifiers.PrimaryReadPlain,
      Hidra.Domain.Verifiers.ExplicitPublicFields,
      Hidra.Domain.Verifiers.NoAuthorizeFalseDefault,
      Hidra.Domain.Verifiers.ResourceAuthorized,
      Hidra.Domain.Verifiers.ModuleRules
    ]
end
