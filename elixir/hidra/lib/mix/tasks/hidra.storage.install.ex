if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Storage.Install do
    @shortdoc "Instala o módulo storage: arquivos anexados (ash_storage), Disk em dev, S3 em produção"
    @moduledoc """
    Instala o módulo `storage` do Hidra: anexos de arquivo pelo `ash_storage` (ash-project).

        mix hidra.storage.install --yes

    Gera e liga:

      * a dependência `ash_storage`, fixada num commit do GitHub (ainda não está no Hex), e o
        `req_s3` (serviço S3 em produção); o formatter;
      * o domain `<App>.Storage` com `<App>.Storage.Blob` (metadados do arquivo) e
        `<App>.Storage.Attachment` (ligação polimórfica a qualquer registro), com o bypass das
        chamadas da própria biblioteca (`AshStorage.Checks.AshStorageInteraction`); a leitura do
        anexo passa pelo registro dono, que o `hidra.gen.attachment` acrescenta;
      * `AshStorage.Service.Test.start()` no `test_helper.exs` (serviço em memória nos testes);
      * com Phoenix, `GET /storage/*` pelo `AshStorage.Plug.DiskServe` (arquivos do serviço Disk
        em dev; nenhum tipo renderiza no navegador, tudo vai como download) e `priv/storage` no
        `.gitignore`.

    Depois: `mix hidra.gen.attachment Dominio.Recurso campo [--many] --yes`, e `mix ash.codegen`
    para as tabelas.
    """

    use Igniter.Mix.Task

    import Hidra.Gen.Install

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Deps, Formatter}

    # Commit do ash_storage validado pelo Hidra (main em 2026-12-01); trocar junto com os testes.
    @ref "04a8bcb2415ed112b2e155b5b47d8ae643ccfa3a"

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [yes: :boolean],
        aliases: [y: :yes],
        composes: ["hidra.gen.domain"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      ctx = context(igniter, [])
      storage = Module.concat(Gen.prefix(igniter), Storage)
      blob = Module.concat(storage, Blob)
      attachment = Module.concat(storage, Attachment)

      igniter
      |> Deps.add_dep({:ash_storage, github: "ash-project/ash_storage", ref: @ref},
        on_exists: :skip,
        yes?: true
      )
      |> Deps.add_dep({:req_s3, "~> 0.2"}, on_exists: :skip, yes?: true)
      |> Formatter.import_dep(:ash_storage)
      |> Igniter.compose_task("hidra.gen.domain", [inspect(storage), "--yes"])
      |> create_resource(blob, blob_body(ctx, attachment), storage)
      |> create_resource(attachment, attachment_body(ctx, blob), storage)
      |> test_service()
      |> row_test(blob, "arquivos", :paginated, "%{}")
      |> row_test(attachment, "anexos", :list, "%{blob_id: seed(#{inspect(blob)}, %{}).id}")
      |> disk_route()
      |> configure_modules([:storage])
      |> Igniter.add_task("deps.get")
      |> Igniter.add_notice(
        "Hidra: anexe arquivos com `mix hidra.gen.attachment Dominio.Recurso campo --yes` e rode " <>
          "`mix ash.codegen` para as tabelas. Em produção, defina STORAGE_BUCKET e as credenciais AWS."
      )
    end

    defp blob_body(ctx, attachment) do
      """
      @moduledoc \"\"\"
      Arquivo guardado (`ash_storage`): nome, tipo, tamanho, checksum e a chave no serviço. Só a
      biblioteca escreve aqui; a leitura passa pelo anexo.
      \"\"\"

      use Ash.Resource,
        domain: #{inspect(Module.split(attachment) |> Enum.drop(-1) |> Module.concat())},
        authorizers: [Ash.Policy.Authorizer],
        extensions: [AshStorage.BlobResource]#{data_layer(ctx, "storage_blobs")}

      blob do
      end

      policies do
        bypass AshStorage.Checks.AshStorageInteraction do
          authorize_if always()
        end

        policy action_type(:read) do
          authorize_if accessing_from(#{inspect(attachment)}, :blob)
        end
      end

      attributes do
        uuid_primary_key :id
      end
      """
    end

    defp attachment_body(ctx, blob) do
      """
      @moduledoc \"\"\"
      Ligação de um arquivo a um registro (`ash_storage`, polimórfica: `record_type` e
      `record_id`). Só a biblioteca escreve aqui; a leitura passa pelo registro dono (cada
      `hidra.gen.attachment` acrescenta o seu `accessing_from`).
      \"\"\"

      use Ash.Resource,
        domain: #{inspect(Module.split(blob) |> Enum.drop(-1) |> Module.concat())},
        authorizers: [Ash.Policy.Authorizer],
        extensions: [AshStorage.AttachmentResource]#{data_layer(ctx, "storage_attachments")}

      attachment do
        blob_resource #{inspect(blob)}
      end

      policies do
        bypass AshStorage.Checks.AshStorageInteraction do
          authorize_if always()
        end
      end

      attributes do
        uuid_primary_key :id
      end
      """
    end

    # Teste do resource (regra struct/resource-has-access-test): a linha gravada direto não aparece
    # numa leitura direta; só se chega ao arquivo pelo registro dono.
    defp row_test(igniter, resource, label, read, extra) do
      app = Igniter.Project.Application.app_name(igniter)
      name = resource |> Module.split() |> List.last() |> Macro.underscore()
      {use_case, igniter} = Gen.use_case(igniter)

      Igniter.create_new_file(
        igniter,
        "test/#{app}/storage/#{name}_test.exs",
        """
        defmodule #{inspect(resource)}Test do
          @moduledoc false
          #{use_case}

          defp assert_hidden({:ok, %{results: rows}}), do: assert(rows == [])
          defp assert_hidden({:ok, rows}), do: assert(rows == [])
          defp assert_hidden({:error, error}), do: assert(%Ash.Error.Forbidden{} = error)

          defp seed(resource, extra) do
            resource
            |> Ash.Generator.seed_input()
            |> Enum.at(0)
            |> Map.merge(extra)
            |> then(&Ash.Seed.seed!(resource, &1))
          end

          test "leitura direta dos #{label} não mostra nada: só pelo registro dono" do
            seed(#{inspect(resource)}, #{extra})

            #{read_assertions(resource, read)}
          end
        end
        """,
        on_exists: :skip
      )
    end

    # O blob exige paginação na leitura; o anexo, não. A linha existe (sem autorização) e o ator
    # comum não a vê: lista vazia (a policy de leitura filtrou) ou recusa (ainda sem policy de
    # leitura, antes do primeiro `hidra.gen.attachment`).
    defp read_assertions(resource, :paginated) do
      """
      assert {:ok, %{results: [_ | _]}} = Ash.read(#{inspect(resource)}, authorize?: false, page: [limit: 10])
          assert_hidden(Ash.read(#{inspect(resource)}, actor: %{id: Ash.UUID.generate()}, page: [limit: 10]))
      """
    end

    defp read_assertions(resource, :list) do
      """
      assert {:ok, [_ | _]} = Ash.read(#{inspect(resource)}, authorize?: false)
          assert_hidden(Ash.read(#{inspect(resource)}, actor: %{id: Ash.UUID.generate()}))
      """
    end

    defp test_service(igniter),
      do: prepend_once(igniter, "test/test_helper.exs", "AshStorage.Service.Test.start()\n")

    defp prepend_once(igniter, path, text) do
      if Igniter.exists?(igniter, path),
        do: update_once(igniter, path, String.trim(text), &(text <> &1)),
        else: igniter
    end

    defp update_once(igniter, path, marker, change) do
      Igniter.update_file(igniter, path, fn source ->
        Rewrite.Source.update(source, :content, &if(&1 =~ marker, do: &1, else: change.(&1)))
      end)
    end

    defp disk_route(igniter) do
      case Phoenix.list_routers(igniter) do
        {igniter, [router]} ->
          if module_source(igniter, router) =~ "AshStorage.Plug.DiskServe",
            do: igniter,
            else:
              igniter
              |> Phoenix.add_scope(
                "/storage",
                ~s|forward "/", AshStorage.Plug.DiskServe, root: "priv/storage", inline: :none\n|,
                router: router
              )
              |> gitignore()

        {igniter, _routers} ->
          igniter
      end
    end

    defp gitignore(igniter) do
      if Igniter.exists?(igniter, ".gitignore"),
        do:
          update_once(
            igniter,
            ".gitignore",
            "priv/storage",
            &(&1 <> "\n# Arquivos do serviço Disk (ash_storage) em dev\n/priv/storage/\n")
          ),
        else: igniter
    end
  end
end
