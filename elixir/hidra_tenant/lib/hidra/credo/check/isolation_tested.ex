defmodule Hidra.Credo.Check.IsolationTested do
  @moduledoc """
  Implementa a regra `tenant/isolation-tested`: todo resource de tenant (`multitenancy` por
  atributo, sem `global? true`) tem, no arquivo de teste do mesmo caminho
  (`lib/app/dominio/x.ex` → `test/app/dominio/x_test.exs`), o teste de isolamento que o
  `hidra.gen.resource --tenant` gera (`describe "isolamento entre tenants"`).
  """

  @rule_id "tenant/isolation-tested"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID102",
    base_priority: :high,
    category: :warning,
    explanations: [check: Message.explanation("tenant/isolation-tested")]

  alias Credo.IssueMeta
  alias Credo.SourceFile

  @impl Credo.Check
  def run(%SourceFile{filename: filename} = source_file, params) do
    source = SourceFile.source(source_file)

    with true <- tenant_resource?(filename, source),
         test = test_path(filename),
         false <- tested?(test) do
      [
        format_issue(IssueMeta.for(source_file, params),
          message: Message.message(Rules.fetch!(@rule_id)) <> " Teste esperado: #{test}.",
          trigger: "multitenancy",
          line_no: line(source)
        )
      ]
    else
      _ -> []
    end
  end

  defp tenant_resource?(filename, source) do
    path = String.replace(filename, "\\", "/")

    Regex.match?(~r{(^|/)lib/}, path) and not Regex.match?(~r{_web(/|\.ex$)}, path) and
      Regex.match?(~r/^\s*multitenancy\s+do\b/m, source) and
      Regex.match?(~r/strategy\(?\s*:attribute/, source) and
      not Regex.match?(~r/global\?\(?\s*true/, source)
  end

  defp test_path(filename) do
    filename
    |> String.replace(~r{(^|/)lib/}, "\\1test/", global: false)
    |> String.replace_suffix(".ex", "_test.exs")
  end

  defp tested?(test), do: File.regular?(test) and File.read!(test) =~ "isolamento entre tenants"

  defp line(source) do
    source
    |> String.split("\n")
    |> Enum.find_index(&Regex.match?(~r/^\s*multitenancy\s+do\b/, &1))
    |> then(&((&1 || 0) + 1))
  end
end
