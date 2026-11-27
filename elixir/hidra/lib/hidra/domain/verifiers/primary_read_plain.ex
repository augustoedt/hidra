defmodule Hidra.Domain.Verifiers.PrimaryReadPlain do
  @moduledoc """
  Regra `api/primary-read-plain`: o read primário de cada resource do domain não tem
  preparation nem filtro. Ordenação no Ash é feita por preparation (`prepare build(sort: ...)`),
  então ela também fica de fora.

  Conta também as preparations globais (bloco `preparations`), que se aplicam a toda read,
  inclusive a primária (`ash/documentation/topics/resources/preparations.md`).

  O Ash já avisa sobre preparations no read primário, mas o aviso pode ser desligado com
  `primary_read_warning?: false`. Esta regra vale mesmo assim e cobre também filtros.

  Documentação: `ash/documentation/topics/actions/read-actions.md` e
  `ash/documentation/topics/resources/relationships.md`.
  """

  use Spark.Dsl.Verifier

  alias Ash.Resource.Info
  alias Hidra.Domain.Verifier

  @impl true
  def verify(dsl) do
    dsl
    |> Verifier.resources()
    |> Enum.flat_map(&errors(dsl, &1))
    |> Verifier.result()
  end

  defp errors(dsl, resource) do
    with %{} = action <- Info.primary_action(resource, :read),
         [_ | _] = problems <- problems(resource, action) do
      [
        Verifier.error(
          "api/primary-read-plain",
          dsl,
          "o read primário #{inspect(action.name)} de #{inspect(resource)} tem " <>
            Enum.join(problems, " e "),
          [:actions, :read, action.name],
          Verifier.anno(action)
        )
      ]
    else
      _ -> []
    end
  end

  defp problems(resource, action) do
    [
      action.preparations != [] && "preparation",
      Info.preparations(resource, :read) != [] && "preparation global (bloco `preparations`)",
      (action.filter != nil or action.filters != []) && "filtro"
    ]
    |> Enum.filter(& &1)
  end
end
