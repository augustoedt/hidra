defmodule Hidra.Modules.Storage do
  @moduledoc """
  Módulo `storage` do Hidra: arquivos anexados aos resources pelo `ash_storage` (ash-project),
  com o serviço por ambiente (Disk em dev, Test nos testes, S3 em produção) e as actions de anexo
  no bloco `permissions`. Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  @impl true
  def name, do: :storage

  @impl true
  def requires, do: []

  @impl true
  def description,
    do: "arquivos anexados (ash_storage): Disk em dev, Test nos testes, S3 em produção"

  @impl true
  def generators do
    [
      %{
        name: "attachment",
        task: Mix.Tasks.Hidra.Gen.Attachment,
        requires: ["o resource existe, com otp_app e data layer que grave"],
        generates: [
          "campo de arquivo (has_one_attached; --many: has_many_attached)",
          "attach_/detach_/purge_<campo> no bloco permissions (com rbac)",
          "serviço por ambiente (Disk, Test, S3) e o teste de anexar, baixar e remover"
        ]
      }
    ]
  end
end
