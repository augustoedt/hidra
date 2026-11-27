defmodule Hidra.Credo.Message do
  @moduledoc """
  Monta a mensagem de um achado Credo a partir de uma regra do catálogo.

  A mensagem começa com `[id]` para o `mix hidra.check` reconhecer a regra, e traz as quatro
  partes para quem roda `mix credo` direto.
  """

  alias Hidra.Rule

  @doc "Mensagem Credo de uma regra: `[id] mensagem Como corrigir: … Ver: …`."
  @spec message(Rule.t()) :: String.t()
  def message(%Rule{} = rule) do
    "[#{rule.id}] #{rule.message} Como corrigir: #{rule.fix} Ver: #{Rule.doc(rule)}"
  end

  @doc "Texto do `mix credo explain` de um check, apontando para o `mix hidra.explain`."
  @spec explanation(String.t()) :: String.t()
  def explanation(id) do
    rule = Hidra.Rules.fetch!(id)

    """
    #{rule.message}

    Por quê: #{rule.why}

    Como corrigir: #{rule.fix}

    Explicação completa, com exemplos: `#{Rule.doc(rule)}`.
    """
  end
end
