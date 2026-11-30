if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Modules.Tenant.Gen do
    @moduledoc """
    O que o módulo tenant acrescenta ao `hidra.gen.resource` (`Hidra.Module.gen_context/2`):
    com `--tenant`, a multitenancy do Ash, o `belongs_to :tenant` e o teste de isolamento; com
    `--global "ADR-..."`, o bloco `tenancy`. Sem nenhuma das duas, recusa (`tenant/declared`).
    """

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Hidra.Gen.Igniter, as: Gen

    @doc "Declara o resource gerado como de tenant ou global."
    @spec context(Igniter.t(), map()) :: {Igniter.t(), map()} | {:error, String.t()}
    def context(igniter, ctx) do
      tenant = tenant_resource(igniter)
      options = ctx.options

      cond do
        ctx.resource == tenant ->
          {igniter, ctx}

        options[:tenant] && options[:global] ->
          {:error, "Use --tenant ou --global, não os dois."}

        options[:tenant] ->
          {tenant(igniter, ctx.resource, tenant), tenant_ctx(ctx, tenant)}

        reason = options[:global] ->
          if Hidra.Tenancy.adr?(reason),
            do: {global(igniter, ctx.resource, reason), ctx},
            else:
              {:error,
               "--global precisa citar um ADR do projeto: --global \"ADR-0003: motivo\" (tenant/global-needs-reason)."}

        true ->
          {:error,
           "Diga se #{inspect(ctx.resource)} é de tenant ou global: --tenant (dado de cliente) ou " <>
             "--global \"ADR-0003: motivo\" (tenant/declared; mix hidra.explain tenant/declared)."}
      end
    end

    @doc """
    Resource de tenant do projeto: o de `config :hidra, tenant_resource:` no `config/config.exs`, ou
    `<App>.Platform.Tenant`.
    """
    @spec tenant_resource(Igniter.t()) :: module()
    def tenant_resource(igniter) do
      igniter = Igniter.include_existing_file(igniter, "config/config.exs")

      with {:ok, source} <- Rewrite.source(igniter.rewrite, "config/config.exs"),
           [_, module] <-
             Regex.run(~r/tenant_resource:\s*([A-Z][\w.]*)/, Rewrite.Source.get(source, :content)) do
        Module.concat([module])
      else
        _ -> Module.concat([Gen.prefix(igniter), Platform, Tenant])
      end
    end

    defp tenant(igniter, resource, tenant) do
      source = Gen.source(igniter, resource)

      igniter
      |> then(fn igniter ->
        if Regex.match?(~r/^\s*multitenancy\s+do\b/m, source),
          do: igniter,
          else:
            ResourceIgniter.add_block(igniter, resource, :multitenancy, """
            strategy :attribute
            attribute :tenant_id
            """)
      end)
      |> ResourceIgniter.add_new_relationship(
        resource,
        :tenant,
        "belongs_to :tenant, #{inspect(tenant)}, allow_nil?: false"
      )
    end

    defp global(igniter, resource, reason) do
      if Gen.source(igniter, resource) =~ ~r/^\s*tenancy\s+do\b/m do
        igniter
      else
        igniter
        |> Spark.Igniter.add_extension(resource, Ash.Resource, :extensions, Hidra.Dsl.Tenancy)
        |> ResourceIgniter.add_block(resource, :tenancy, "global #{inspect(reason)}\n")
      end
    end

    defp tenant_ctx(ctx, tenant) do
      %{ctx | test_tenant: tenant, extra_tests: ctx.extra_tests <> isolation_tests(ctx, tenant)}
    end

    # O isolamento é do Ash (filtro pelo tenant), não da policy: o teste roda sem autorização para
    # provar só o filtro.
    defp isolation_tests(ctx, tenant) do
      """

        describe "isolamento entre tenants" do
          setup do
            other = Ash.Seed.seed!(#{inspect(tenant)}, %{name: "Cliente B", slug: "b-\#{System.unique_integer([:positive])}"})

            record =
              #{ctx.short}
              |> Ash.Changeset.for_create(:create, input(),
                tenant: Process.get(:tenant),
                authorize?: false
              )
              |> Ash.create!()

            %{other: other.id, record: record}
          end

          test "o registro de um tenant não aparece em outro", %{other: other} do
            assert {:ok, []} = Ash.read(#{ctx.short}, tenant: other, authorize?: false)
          end

          test "outro tenant não altera nem exclui o registro", %{other: other, record: record} do
            assert {:error, _} =
                     record
                     |> Ash.Changeset.for_update(:update, %{}, tenant: other, authorize?: false)
                     |> Ash.update()

            assert {:error, _} = Ash.destroy(record, tenant: other, authorize?: false)
          end

          test "sem tenant a leitura é recusada" do
            assert {:error, _} = Ash.read(#{ctx.short}, authorize?: false)
          end
        end
      """
    end
  end
end
