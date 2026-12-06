if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Attachment do
    @shortdoc "Anexa um campo de arquivo a um resource (ash_storage), com permissão, serviço por ambiente e teste"
    @moduledoc """
    Acrescenta um campo de arquivo a um resource (módulo storage, `ash_storage`).

        mix hidra.gen.attachment Arquivos.Documento arquivo --yes
        mix hidra.gen.attachment Vendas.Pedido comprovantes --many --permission pedidos_manage --yes

    Gera:

      * no resource: a extensão `AshStorage`, o bloco `storage` com `has_one_attached :campo` (ou
        `has_many_attached` com `--many`) e as actions que a biblioteca cria (`attach_<campo>`,
        `detach_<campo>`, `purge_<campo>`) no bloco `permissions`, com `--permission` (padrão: a
        de gerenciar do resource, `<plural>_manage`);
      * no `<App>.Storage.Attachment`: a leitura do anexo pelo resource dono (`accessing_from`);
      * o serviço por ambiente: `Disk` em `priv/storage` no dev, `Test` (em memória) nos testes e
        `S3` em produção, com o bucket de `STORAGE_BUCKET`;
      * o teste: quem pode anexa, baixa o conteúdo de volta e remove; quem só lê é recusado.

    O resource precisa de `otp_app` no `use` (o `hidra.gen.resource` já põe) e de data layer que
    grave (Postgres; ETS nos testes). Idempotente.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Project.Config
    alias Mix.Tasks.Hidra.Gen.Domain

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:resource, :field],
        schema: [many: :boolean, permission: :string, yes: :boolean],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      resource = Domain.module(igniter, igniter.args.positional.resource)
      field = String.to_atom(igniter.args.positional.field)
      {plural, _singular} = Gen.names(resource)
      storage = Module.concat(Gen.prefix(igniter), Storage)

      ctx = %{
        resource: resource,
        field: field,
        many?: igniter.args.options[:many] == true,
        permission: igniter.args.options[:permission] || "#{plural}_manage",
        app: Igniter.Project.Application.app_name(igniter),
        blob: Module.concat(storage, Blob),
        attachment: Module.concat(storage, Attachment),
        rbac?: Gen.hooks(igniter, :gen_action, 2) != []
      }

      with :ok <- check_module(igniter),
           {true, igniter} <- Gen.exists?(igniter, resource),
           {true, igniter} <- Gen.exists?(igniter, ctx.attachment) do
        igniter
        |> storage_block(ctx)
        |> permissions(ctx)
        |> read_policy(ctx)
        |> services(ctx)
        |> create_test(ctx)
      else
        {:error, message} ->
          Igniter.add_issue(igniter, message)

        {false, igniter} ->
          Igniter.add_issue(
            igniter,
            "#{inspect(resource)} ou #{inspect(ctx.attachment)} não existe: crie o resource com " <>
              "`mix hidra.gen.resource` e instale o storage com `mix hidra.storage.install --yes`."
          )
      end
    end

    defp check_module(igniter) do
      if :storage in Gen.enabled_modules(igniter),
        do: :ok,
        else:
          {:error, "O módulo storage não está ligado: rode `mix hidra.storage.install --yes`."}
    end

    defp attached(%{many?: true, field: field}), do: "has_many_attached #{inspect(field)}"
    defp attached(%{field: field}), do: "has_one_attached #{inspect(field)}"

    defp storage_block(igniter, ctx) do
      source = Gen.source(igniter, ctx.resource)

      cond do
        Regex.match?(~r/has_(one|many)_attached\(?\s*#{inspect(ctx.field)}\b/, source) ->
          igniter

        Regex.match?(~r/^\s*storage\s+do\b/m, source) ->
          Ash.Resource.Igniter.add_block(igniter, ctx.resource, :storage, attached(ctx))

        true ->
          igniter
          |> Spark.Igniter.add_extension(ctx.resource, base(source), :extensions, AshStorage)
          |> Ash.Resource.Igniter.add_block(ctx.resource, :storage, """
          blob_resource #{inspect(ctx.blob)}
          attachment_resource #{inspect(ctx.attachment)}
          #{attached(ctx)}
          """)
      end
    end

    defp base(source),
      do: if(source =~ ~r/use\s+Hidra\.Resource\b/, do: Hidra.Resource, else: Ash.Resource)

    # As actions que o ash_storage cria no resource entram no bloco `permissions` (com o rbac).
    defp permissions(igniter, %{rbac?: false}), do: igniter

    defp permissions(igniter, ctx) do
      names = Enum.map(~w(attach detach purge), &:"#{&1}_#{ctx.field}")
      hook_ctx = %{resource: ctx.resource, name: names, opts: [permission: ctx.permission]}

      Enum.reduce(Gen.hooks(igniter, :gen_action, 2), igniter, fn hook, igniter ->
        case hook.gen_action(igniter, hook_ctx) do
          {:error, message} -> Igniter.add_issue(igniter, message)
          igniter -> igniter
        end
      end)
    end

    # A leitura do anexo passa pelo resource dono: uma linha por campo na policy de leitura.
    defp read_policy(igniter, ctx) do
      line = "authorize_if accessing_from(#{inspect(ctx.resource)}, #{inspect(ctx.field)})"
      path = Igniter.Project.Module.proper_location(igniter, ctx.attachment)

      Igniter.update_file(igniter, path, fn source ->
        Rewrite.Source.update(source, :content, &add_read_line(&1, line))
      end)
    end

    defp add_read_line(content, line) do
      cond do
        String.contains?(content, line) ->
          content

        content =~ ~r/policy\(?\s*action_type\(:read\)\)?\s+do\n/ ->
          Regex.replace(
            ~r/(policy\(?\s*action_type\(:read\)\)?\s+do\n)(\s*)/,
            content,
            "\\1\\2#{line}\n\\2",
            global: false
          )

        true ->
          Regex.replace(
            ~r/(\n(\s*)bypass\(?\s*AshStorage\.Checks\.AshStorageInteraction\)?\s+do\n.*?\n\s*end\n)/s,
            content,
            "\\1\n\\2policy action_type(:read) do\n\\2  #{line}\n\\2end\n",
            global: false
          )
      end
    end

    defp services(igniter, ctx) do
      key = [ctx.resource, :storage, :service]

      igniter
      |> Config.configure_new(
        "dev.exs",
        ctx.app,
        key,
        {:code, quote(do: {AshStorage.Service.Disk, root: "priv/storage", base_url: "/storage"})}
      )
      |> Config.configure_new(
        "test.exs",
        ctx.app,
        key,
        {:code, quote(do: {AshStorage.Service.Test, []})}
      )
      |> Config.configure_runtime_env(
        :prod,
        ctx.app,
        key,
        {:code, quote(do: {AshStorage.Service.S3, bucket: System.fetch_env!("STORAGE_BUCKET")})}
      )
    end

    defp create_test(igniter, ctx) do
      app = ctx.app
      domain = ctx.resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
      domain_dir = domain |> Module.split() |> List.last() |> Macro.underscore()
      {_plural, singular} = Gen.names(ctx.resource)
      {use_case, igniter} = Gen.use_case(igniter)
      read_permission = String.replace_suffix(ctx.permission, "_manage", "_read")

      Igniter.create_new_file(
        igniter,
        "test/#{app}/#{domain_dir}/#{singular}_#{ctx.field}_test.exs",
        """
        defmodule #{inspect(ctx.resource)}#{Macro.camelize(to_string(ctx.field))}Test do
          @moduledoc false
          #{use_case}

          alias #{inspect(ctx.resource)}

          setup do
            AshStorage.Service.Test.reset!()
            :ok
          end

          #{actors(ctx, read_permission)}

          defp record do
            #{short(ctx.resource)}
            |> Ash.Generator.seed_input()
            |> Enum.at(0)
            |> then(&Ash.Seed.seed!(#{short(ctx.resource)}, &1))
          end

          defp attach(record, actor) do
            record
            |> Ash.Changeset.for_update(
              :attach_#{ctx.field},
              %{io: "conteúdo", filename: "arquivo.txt", content_type: "text/plain"},
              actor: actor
            )
            |> Ash.update()
          end

          test "quem pode anexa, baixa o conteúdo de volta e remove" do
            assert {:ok, record} = attach(record(), manager())
            record = Ash.load!(record, [#{ctx.field}: :blob], actor: manager())
            [attachment | _] = List.wrap(record.#{ctx.field})

            assert {:ok, "conteúdo"} = AshStorage.Service.Test.download(attachment.blob.key, [])

            assert {:ok, record} =
                     record
                     |> Ash.Changeset.for_update(:purge_#{ctx.field}, #{purge_args(ctx)}, actor: manager())
                     |> Ash.update()

            assert {:error, _} = AshStorage.Service.Test.download(attachment.blob.key, [])
            assert record |> Ash.load!(#{inspect(ctx.field)}, actor: manager()) |> Map.get(#{inspect(ctx.field)}) |> List.wrap() == []
          end

          test "quem não pode gerenciar não anexa" do
            assert {:error, %Ash.Error.Forbidden{}} = attach(record(), reader())
          end
        end
        """,
        on_exists: :skip
      )
    end

    defp purge_args(%{many?: true}), do: "%{all: true}"
    defp purge_args(_ctx), do: "%{}"

    defp actors(%{rbac?: true} = ctx, read_permission) do
      """
      defp manager,
            do: %{id: Ash.UUID.generate(), role: %{permissions: [:#{read_permission}, :#{ctx.permission}]}}

        defp reader, do: %{id: Ash.UUID.generate(), role: %{permissions: [:#{read_permission}]}}
      """
    end

    defp actors(_ctx, _read_permission) do
      """
      defp manager, do: %{id: Ash.UUID.generate()}
        defp reader, do: nil
      """
    end

    defp short(module), do: module |> Module.split() |> List.last()
  end
end
