defmodule Hidra.Credo.Check.NoTenantFromParams do
  @moduledoc """
  Implementa a regra `tenant/no-tenant-from-params`: arquivos da web não passam `tenant:` nem chamam
  `set_tenant`. O tenant da web vem só do `current_scope` (`scope: socket.assigns.current_scope`),
  montado a partir da conta logada (ADR 0006).
  """

  @rule_id "tenant/no-tenant-from-params"

  alias Hidra.Credo.Message
  alias Hidra.Rules

  use Credo.Check,
    id: "HID101",
    base_priority: :high,
    category: :warning,
    explanations: [check: Message.explanation("tenant/no-tenant-from-params")]

  alias Credo.Code
  alias Credo.IssueMeta
  alias Hidra.Credo.WebFile

  @impl Credo.Check
  def run(%Credo.SourceFile{filename: filename} = source_file, params) do
    if WebFile.web?(filename) do
      issue_meta = IssueMeta.for(source_file, params)

      source_file
      |> Code.ast()
      |> elem(1)
      |> lines()
      |> Enum.map(&issue(issue_meta, &1))
    else
      []
    end
  end

  defp lines(ast) do
    {_ast, found} =
      Macro.prewalk(ast, [], fn
        {{:., meta, [_module, :set_tenant]}, _, _} = node, acc ->
          {node, [{meta[:line], "set_tenant"} | acc]}

        {_call, meta, args} = node, acc when is_list(args) ->
          if Keyword.has_key?(meta, :line) and Enum.any?(args, &tenant_pair?/1),
            do: {node, [{meta[:line], "tenant:"} | acc]},
            else: {node, acc}

        node, acc ->
          {node, acc}
      end)

    found |> Enum.reverse() |> Enum.uniq()
  end

  defp tenant_pair?(list) when is_list(list), do: Enum.any?(list, &match?({:tenant, _}, &1))
  defp tenant_pair?(_other), do: false

  defp issue(issue_meta, {line, trigger}) do
    format_issue(issue_meta,
      message: Message.message(Rules.fetch!(@rule_id)),
      trigger: trigger,
      line_no: line
    )
  end
end
