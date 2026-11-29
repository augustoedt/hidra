defmodule Hidra.Modules.Admin do
  @moduledoc """
  Módulo `admin` do Hidra (admin LiveView). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  @impl true
  def name, do: :admin

  @impl true
  def requires, do: [:accounts, :rbac]

  @impl true
  def description, do: "admin LiveView"

  @impl true
  def generators do
    [
      %{
        name: "admin",
        task: Mix.Tasks.Hidra.Gen.Admin,
        requires: [
          "shell do admin (mix hidra.admin.install)",
          "resource compilado, com a code interface do hidra.gen.resource e read paginada"
        ],
        generates: [
          "telas index, show e form (LiveView) com botões por can_<define>?",
          "rotas na live session :hidra_admin, item do menu e teste"
        ]
      }
    ]
  end
end
