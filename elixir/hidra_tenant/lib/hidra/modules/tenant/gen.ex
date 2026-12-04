if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Modules.Tenant.Gen do
    @moduledoc """
    O que o módulo tenant acrescenta ao `hidra.gen.resource` (`Hidra.Module.gen_context/2`):
    com `--tenant`, a multitenancy do Ash, o `belongs_to :tenant` e o teste de isolamento; com
    `--tenant --unit`, também a unidade (`belongs_to :unit` e as policies: conta com unidade só
    alcança a própria); com `--global "ADR-..."`, o bloco `tenancy`. Sem nenhuma, recusa
    (`tenant/declared`).
    """

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Hidra.Gen.Igniter, as: Gen

    @doc "Declara o resource gerado como de tenant ou global."
    @spec context(Igniter.t(), map()) :: {Igniter.t(), map()} | {:error, String.t()}
    def context(igniter, ctx) do
      tenant = tenant_resource(igniter)

      if ctx.resource == tenant,
        do: {igniter, ctx},
        else: declare(mode(ctx.options), igniter, ctx, tenant)
    end

    # O que as opções pedem: :tenant, :unit, {:global, motivo} ou {:error, mensagem}.
    defp mode(options) do
      cond do
        options[:tenant] && options[:global] ->
          {:error, "Use --tenant ou --global, não os dois."}

        options[:unit] && !options[:tenant] ->
          {:error, "--unit vale só para resource de tenant: use --tenant --unit."}

        options[:unit] ->
          :unit

        options[:tenant] ->
          :tenant

        options[:global] ->
          {:global, options[:global]}

        true ->
          :none
      end
    end

    defp declare({:error, message}, _igniter, _ctx, _tenant), do: {:error, message}
    defp declare(:unit, igniter, ctx, tenant), do: unit(igniter, ctx, tenant)

    defp declare(:tenant, igniter, ctx, tenant),
      do: {tenant(igniter, ctx.resource, tenant), tenant_ctx(ctx, tenant)}

    defp declare({:global, reason}, igniter, ctx, _tenant) do
      if Hidra.Tenancy.adr?(reason),
        do: {global(igniter, ctx.resource, reason), ctx},
        else:
          {:error,
           "--global precisa citar um ADR do projeto: --global \"ADR-0003: motivo\" (tenant/global-needs-reason)."}
    end

    defp declare(:none, _igniter, ctx, _tenant) do
      {:error,
       "Diga se #{inspect(ctx.resource)} é de tenant ou global: --tenant (dado de cliente) ou " <>
         "--global \"ADR-0003: motivo\" (tenant/declared; mix hidra.explain tenant/declared)."}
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

    @doc """
    Resource de unidade do projeto: o de `config :hidra, unit_resource:`, ou
    `<App>.Platform.Unit`.
    """
    @spec unit_resource(Igniter.t()) :: module()
    def unit_resource(igniter) do
      igniter = Igniter.include_existing_file(igniter, "config/config.exs")

      with {:ok, source} <- Rewrite.source(igniter.rewrite, "config/config.exs"),
           [_, module] <-
             Regex.run(~r/unit_resource:\s*([A-Z][\w.]*)/, Rewrite.Source.get(source, :content)) do
        Module.concat([module])
      else
        _ -> Module.concat([Gen.prefix(igniter), Platform, Unit])
      end
    end

    defp unit(igniter, ctx, tenant) do
      unit = unit_resource(igniter)

      case Gen.exists?(igniter, unit) do
        {false, _igniter} ->
          {:error,
           "#{inspect(unit)} não existe: rode `mix hidra.tenant.install --units --yes` antes de --unit."}

        {true, igniter} ->
          igniter =
            igniter
            |> tenant(ctx.resource, tenant)
            |> ResourceIgniter.add_new_relationship(
              ctx.resource,
              :unit,
              "belongs_to :unit, #{inspect(unit)}, allow_nil?: false, public?: true"
            )
            |> accept_unit(ctx)
            |> unit_policies(ctx.resource)
            |> unit_in_tenant(ctx.resource, unit)

          {igniter, ctx |> tenant_ctx(tenant) |> unit_ctx(unit)}
      end
    end

    # O create gerado aceita `unit_id` (a conta sem unidade escolhe; a com unidade só a própria).
    defp accept_unit(igniter, %{created?: false} = ctx) do
      Igniter.add_notice(
        igniter,
        "#{inspect(ctx.resource)} já existia: acrescente :unit_id ao accept das actions de create."
      )
    end

    defp accept_unit(igniter, ctx) do
      Igniter.update_elixir_file(
        igniter,
        Igniter.Project.Module.proper_location(igniter, ctx.resource),
        fn zipper ->
          source = zipper |> Sourceror.Zipper.topmost_root() |> Sourceror.to_string()

          if source =~ ":unit_id" do
            {:ok, zipper}
          else
            new =
              source
              |> String.replace(~r/create: \[\]/, "create: [:unit_id]", global: false)
              |> String.replace(~r/create: \[(?!:unit_id)/, "create: [:unit_id, ", global: false)

            {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
          end
        end
      )
    end

    defp unit_policies(igniter, resource) do
      if Gen.source(igniter, resource) =~ "Hidra.Tenancy.Checks.ActorUnit" do
        igniter
      else
        ResourceIgniter.add_block(igniter, resource, :policies, """
        # Unidade: conta com unidade só alcança a própria; conta sem unidade, o tenant todo.
        policy action_type(:create) do
          authorize_if Hidra.Tenancy.Checks.ActorUnit
        end

        policy action_type([:read, :update, :destroy]) do
          authorize_if expr(is_nil(^actor(:unit_id)))
          authorize_if expr(unit_id == ^actor(:unit_id))
        end
        """)
      end
    end

    # A unidade precisa ser do mesmo tenant: a validação recusa com mensagem, e no Postgres a chave
    # estrangeira composta `(unit_id, tenant_id)` recusa também fora do Ash.
    defp unit_in_tenant(igniter, resource, unit) do
      source = Gen.source(igniter, resource)

      igniter
      |> then(fn igniter ->
        if source =~ "Hidra.Tenancy.Validations.UnitInTenant",
          do: igniter,
          else:
            ResourceIgniter.add_block(igniter, resource, :validations, """
            validate {Hidra.Tenancy.Validations.UnitInTenant, unit: #{inspect(unit)}},
              where: [changing(:unit_id)]
            """)
      end)
      |> then(fn igniter ->
        if source =~ "AshPostgres.DataLayer" and not (source =~ "reference :unit"),
          do:
            ResourceIgniter.add_block(igniter, resource, :postgres, """
            references do
              reference :unit, match_with: [tenant_id: :tenant_id], match_type: :full
            end
            """),
          else: igniter
      end)
    end

    defp unit_ctx(ctx, unit) do
      %{
        ctx
        | test_setup: ctx.test_setup <> unit_setup(unit),
          input_extra: "%{unit_id: Process.get(:unit)}",
          extra_tests: ctx.extra_tests <> unit_tests(ctx, unit)
      }
    end

    defp unit_setup(unit) do
      """
          unit = Ash.Seed.seed!(#{inspect(unit)}, %{name: "Unidade A", tenant_id: Process.get(:tenant)})
          Process.put(:unit, unit.id)
      """
    end

    defp unit_tests(ctx, unit) do
      """

        describe "unidades" do
          setup do
            other = Ash.Seed.seed!(#{inspect(unit)}, %{name: "Unidade B", tenant_id: Process.get(:tenant)})
            %{own: Process.get(:unit), other: other.id}
          end

          defp create_in(actor, unit) do
            #{ctx.short}
            |> Ash.Changeset.for_create(:create, Map.put(input(), :unit_id, unit), opts(actor))
            |> Ash.create()
          end

          test "conta com unidade cria só na própria", %{own: own, other: other} do
            in_own = Map.put(writer(), :unit_id, own)
            assert {:ok, _} = create_in(in_own, own)
            assert {:error, %Ash.Error.Forbidden{}} = create_in(in_own, other)
          end

          test "unidade de outro tenant é recusada" do
            outro = Ash.Seed.seed!(#{inspect(ctx.test_tenant)}, %{name: "Cliente B", slug: "b-\#{System.unique_integer([:positive])}"})
            alheia = Ash.Seed.seed!(#{inspect(unit)}, %{name: "Unidade de B", tenant_id: outro.id})

            assert {:error, %Ash.Error.Invalid{} = error} = create_in(writer(), alheia.id)
            assert Exception.message(error) =~ "unidade não pertence a este tenant"
          end

          test "conta com unidade lê só a própria; sem unidade, todas", %{own: own, other: other} do
            {:ok, _} = create_in(writer(), own)
            {:ok, _} = create_in(writer(), other)

            assert {:ok, [record]} = Ash.read(#{ctx.short}, opts(Map.put(writer(), :unit_id, own)))
            assert record.unit_id == own
            assert {:ok, [_, _]} = Ash.read(#{ctx.short}, opts(writer()))
          end
        end
      """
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
