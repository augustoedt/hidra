defmodule Hidra.Finding do
  @moduledoc """
  Um achado do `mix hidra.check`, com as chaves da saída JSON: `rule`, `severity`, `file`,
  `line`, `message`, `why`, `fix`, `doc` e, quando houver, `detail` (saída bruta da ferramenta).

  As mesmas chaves valem para os achados do front, para o agente tratar os dois lados igual.
  """

  alias Hidra.Rule

  @enforce_keys [:rule, :message, :why, :fix, :doc]
  defstruct [:rule, :file, :line, :message, :why, :fix, :doc, :detail, severity: "error"]

  @type t :: %__MODULE__{
          rule: String.t(),
          severity: String.t(),
          file: String.t() | nil,
          line: pos_integer() | nil,
          message: String.t(),
          why: String.t(),
          fix: String.t(),
          doc: String.t(),
          detail: String.t() | nil
        }

  @doc """
  Achado de uma regra do catálogo. `opts` aceita `:file`, `:line`, `:message` (substitui a
  mensagem da regra) e `:detail`.
  """
  @spec from_rule(String.t(), keyword()) :: t()
  def from_rule(rule_id, opts \\ []) do
    rule = Hidra.Rules.fetch!(rule_id)

    %__MODULE__{
      rule: rule.id,
      file: opts[:file],
      line: opts[:line],
      message: opts[:message] || rule.message,
      why: rule.why,
      fix: rule.fix,
      doc: Rule.doc(rule),
      detail: opts[:detail]
    }
  end

  @doc "Mapa com as chaves da saída JSON, sem `detail` quando ele é nulo."
  @spec to_map(t()) :: map()
  def to_map(%__MODULE__{} = finding) do
    finding
    |> Map.from_struct()
    |> Enum.reject(fn {key, value} -> key == :detail and is_nil(value) end)
    |> Map.new(fn {key, value} -> {Atom.to_string(key), value} end)
  end

  @doc """
  Texto no formato de quatro partes:

      [ash/no-ash-in-web] lib/meu_app_web/live/x.ex:12
      A web não chama Ash direto.
      Por quê: …
      Como corrigir: …
      Ver: mix hidra.explain ash/no-ash-in-web
  """
  @spec to_text(t()) :: String.t()
  def to_text(%__MODULE__{} = finding) do
    [
      "[#{finding.rule}]#{location(finding)}",
      finding.message,
      "Por quê: " <> finding.why,
      "Como corrigir: " <> finding.fix,
      "Ver: " <> finding.doc
    ]
    |> Kernel.++(if finding.detail, do: ["", indent(finding.detail)], else: [])
    |> Enum.join("\n")
  end

  defp location(%{file: nil}), do: ""
  defp location(%{file: file, line: nil}), do: " " <> file
  defp location(%{file: file, line: line}), do: " #{file}:#{line}"

  defp indent(text), do: text |> String.split("\n") |> Enum.map_join("\n", &("    " <> &1))
end
