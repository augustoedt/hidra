defmodule Hidra.Modules.Accounts do
  @moduledoc """
  Módulo `accounts` do Hidra (autenticação, User, realms e perfis). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  @impl true
  def name, do: :accounts

  @impl true
  def requires, do: []

  @impl true
  def description, do: "autenticação, User, realms e perfis"
end
