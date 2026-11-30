defmodule Hidra.Domain.Verifiers.ModuleRules do
  @moduledoc """
  Regras dos módulos que olham todos os resources de um domain (`Hidra.Module.verify_domain/1`),
  por exemplo `tenant/declared`. Roda só os módulos ligados no projeto (`Hidra.Modules.compiling/0`).
  """

  use Spark.Dsl.Verifier

  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    enabled = Hidra.Modules.compiling()

    Hidra.Modules.loaded()
    |> Enum.filter(&(&1.name() in enabled and function_exported?(&1, :verify_domain, 1)))
    |> Enum.flat_map(& &1.verify_domain(dsl))
    |> Verifier.result()
  end
end
