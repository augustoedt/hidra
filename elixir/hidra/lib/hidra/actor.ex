defmodule Hidra.Actor do
  @moduledoc """
  Atores do núcleo do Hidra.

  `system/0` é o ator das operações de sistema (seed, criação do perfil no cadastro, carga do
  papel da sessão, jobs): nada no projeto usa `authorize?: false` (regras
  `ash/no-authorize-false-in-web` e `api/no-authorize-false-default`). Tem `system?: true`, para
  policies Ash comuns (`actor_attribute_equals(:system?, true)`), e a permissão reservada `:system`,
  para o bypass que o módulo rbac gera (ADR 0016). Não tem `status`.
  """

  @spec system() :: map()
  def system, do: %{id: nil, system?: true, role: %{permissions: [:system]}}
end
