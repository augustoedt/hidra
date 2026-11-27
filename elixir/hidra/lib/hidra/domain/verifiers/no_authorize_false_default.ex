defmodule Hidra.Domain.Verifiers.NoAuthorizeFalseDefault do
  @moduledoc """
  Regra `api/no-authorize-false-default`: nenhum `define` de code interface, no domain ou no
  resource, tem `authorize?: false` em `default_options`.

  O `default_options` é mesclado a toda chamada da função gerada (guia Code Interface, seção
  Default Options), então um `authorize?: false` ali faz quem chama pular a autorização sem que
  isso apareça na chamada. `default_options` dado como função não é inspecionável pela regra; é um
  limite conhecido (o `authorize :always` que cobriria o caso foi revisto no ADR 0016).
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    domain_defines =
      for ref <- Ash.Domain.Info.resource_references(dsl),
          define <- ref.definitions,
          do: {ref.resource, define}

    resource_defines =
      for resource <- Verifier.resources(dsl),
          define <- Info.interfaces(resource),
          do: {resource, define}

    (domain_defines ++ resource_defines)
    |> Enum.filter(fn {_resource, define} -> authorize_false?(define.default_options) end)
    |> Enum.map(fn {resource, define} ->
      Verifier.error(
        "api/no-authorize-false-default",
        dsl,
        "o define #{inspect(define.name)} de #{inspect(resource)} tem `authorize?: false` em default_options",
        [:resources, :define, define.name],
        Verifier.anno(define)
      )
    end)
    |> Verifier.result()
  end

  defp authorize_false?(options) when is_list(options), do: options[:authorize?] == false
  defp authorize_false?(_function_or_nil), do: false
end
