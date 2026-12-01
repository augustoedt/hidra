defmodule Hidra.Modules.Audit do
  @moduledoc """
  Módulo `audit` do Hidra (auditoria com AshPaperTrail). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  @impl true
  def questions do
    [
      %{
        id: "audit",
        text: "Precisa saber quem mudou cada registro e quando (histórico de alterações)?",
        why:
          "O hidra.gen.audit liga o AshPaperTrail no recurso; o detalhe no admin mostra o histórico.",
        type: "choice",
        when: nil,
        answers: [
          %{
            value: "sim",
            label: "Sim",
            effect: %{steps: [%{"gen" => "audit", "args" => ["<Resource>"], "opts" => %{}}]}
          },
          %{value: "nao", label: "Não", effect: %{}}
        ]
      }
    ]
  end

  @impl true
  def name, do: :audit

  @impl true
  def requires, do: []

  @impl true
  def description, do: "auditoria com AshPaperTrail"

  @impl true
  def generators do
    [
      %{
        name: "audit",
        task: Mix.Tasks.Hidra.Gen.Audit,
        requires: [
          "o resource existe",
          "ash_paper_trail instalado (mix igniter.install ash_paper_trail)"
        ],
        generates: [
          "AshPaperTrail no resource (changes_only, ator, segredo redigido, leitura pela do registro)",
          "AshPaperTrail.Domain com include_versions? no domain",
          "teste de auditoria"
        ]
      }
    ]
  end
end
