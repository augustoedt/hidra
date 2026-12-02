defmodule Hidra.Modules.Typescript do
  @moduledoc """
  Módulo `typescript` do Hidra: o cliente TypeScript pelo `ash_typescript` (ADR 0024), com o RPC no
  pipeline da API (token) e por Channel. Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  alias Hidra.Modules.Typescript.Gen, as: TypescriptGen
  alias Hidra.Rule

  @rules [
    %Rule{
      id: "typescript/use-hidra-rpc",
      mechanism: "Credo (Hidra.Credo.Check.UseHidraRpc)",
      origin:
        "Spike do ash_typescript: pelo HTTP, o tenant mandado pelo cliente vence o da conta",
      refs: ["ash/documentation/topics/advanced/multitenancy.md"],
      message: "A web chama o RPC do ash_typescript sem passar pelo Hidra.Rpc.",
      why:
        "O `AshTypescript.Rpc.run_action` aceita um `tenant` vindo do cliente, com precedência sobre o " <>
          "tenant da conta. Num projeto com tenant, a conta de um cliente leria os dados de outro. O " <>
          "`Hidra.Rpc` descarta esse parâmetro.",
      fix:
        "Troque `AshTypescript.Rpc.run_action(app, conn, params)` por `Hidra.Rpc.run(app, conn, params)` " <>
          "(e `validate_action` por `Hidra.Rpc.validate/3`).",
      bad: """
      def run(conn, params), do: json(conn, AshTypescript.Rpc.run_action(:meu_app, conn, params))
      """,
      good: """
      def run(conn, params), do: json(conn, Hidra.Rpc.run(:meu_app, conn, params))
      """
    }
  ]

  @impl true
  def name, do: :typescript

  @impl true
  def requires, do: []

  @impl true
  def description, do: "cliente TypeScript pelo ash_typescript (RPC com token e Channels)"

  @impl true
  def rules, do: @rules

  @impl true
  def credo_checks, do: [Hidra.Credo.Check.UseHidraRpc]

  @compile {:no_warn_undefined, [Hidra.Modules.Typescript.Gen]}

  @impl true
  def gen_context(igniter, ctx), do: TypescriptGen.context(igniter, ctx)

  @impl true
  def questions do
    [
      %{
        id: "rpc",
        text: "O front ou o app em TypeScript vai usar este recurso (listar, criar, editar)?",
        why:
          "Com --rpc o recurso vira funções TypeScript tipadas (ash_typescript), pelo HTTP com token e pelo Channel.",
        type: "choice",
        when: nil,
        answers: [
          %{value: "sim", label: "Sim", effect: %{resource_opts: %{"rpc" => true}}},
          %{value: "nao", label: "Não", effect: %{}}
        ]
      }
    ]
  end
end
