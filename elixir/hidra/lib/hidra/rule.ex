defmodule Hidra.Rule do
  @moduledoc """
  Uma regra do Hidra: o texto que aparece no achado, no `mix hidra.explain` e na saída JSON.

  Toda regra tem as quatro partes da mensagem (`message`, `why`, `fix` e o comando de `doc`),
  mais os exemplos do caso errado e do certo e a correção que a originou.

  `refs` lista as páginas da documentação em que a regra se apoia, como caminhos relativos a
  `deps/` (por exemplo `ash/documentation/topics/security/policies.md`), na versão fixada pelo
  Hidra (ADR 0011).

  `module` é o módulo do Hidra a que a regra pertence (`Hidra.Modules`, ADR 0021): a regra só vale
  em projeto com o módulo ligado.
  """

  @enforce_keys [:id, :message, :why, :fix, :mechanism, :origin]
  defstruct [
    :id,
    :message,
    :why,
    :fix,
    :mechanism,
    :origin,
    bad: nil,
    good: nil,
    refs: [],
    module: :core
  ]

  @type t :: %__MODULE__{
          id: String.t(),
          message: String.t(),
          why: String.t(),
          fix: String.t(),
          mechanism: String.t(),
          origin: String.t(),
          bad: String.t() | nil,
          good: String.t() | nil,
          refs: [String.t()],
          module: atom()
        }

  @doc "Comando que imprime a explicação completa da regra."
  @spec doc(t() | String.t()) :: String.t()
  def doc(%__MODULE__{id: id}), do: doc(id)
  def doc(id) when is_binary(id), do: "mix hidra.explain " <> id
end
