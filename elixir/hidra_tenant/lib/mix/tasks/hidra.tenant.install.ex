if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Tenant.Install do
    @shortdoc "Instala o módulo tenant: o resource de tenant e as regras tenant/*"

    @moduledoc """
    Instala o módulo `tenant` do Hidra (ADR 0006, ADR 0022):

        mix hidra.tenant.install --yes

    Gera o domain `Platform` com o resource `Tenant` (`name`, `slug` único, `status`), grava
    `config :hidra, tenant_resource:` e liga o módulo em `config :hidra, modules`. Com `--units`,
    gera também `Platform.Unit`, a unidade dentro do tenant (filial, setor): conta com unidade só
    alcança a própria (`hidra.gen.resource ... --tenant --unit`). Depois, todo
    resource declara se é de tenant (`mix hidra.gen.resource ... --tenant`) ou global (com ADR).
    Normalmente chamado pelo `mix hidra.install --with tenant`.
    """

    use Igniter.Mix.Task

    import Hidra.Gen.Install

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.Common
    alias Igniter.Project.Config
    alias Igniter.Project.Module, as: ProjectModule

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [units: :boolean, yes: :boolean],
        aliases: [y: :yes],
        composes: ["hidra.gen.domain", "hidra.gen.resource"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      tenant = Module.concat([Gen.prefix(igniter), Platform, Tenant])
      {exists?, igniter} = Gen.exists?(igniter, tenant)

      igniter
      |> Config.configure_new("config.exs", :hidra, [:tenant_resource], tenant)
      |> configure_modules([:tenant])
      |> Igniter.compose_task("hidra.gen.domain", ["Platform", "--yes"])
      |> then(fn igniter ->
        if exists?,
          do: igniter,
          else:
            Igniter.compose_task(igniter, "hidra.gen.resource", [
              "Platform.Tenant",
              "--attrs",
              "name:string:required,slug:string:required",
              "--label",
              "clientes",
              "--yes"
            ])
      end)
      |> ResourceIgniter.add_new_attribute(tenant, :status, """
      attribute :status, :atom do
        allow_nil? false
        default :active
        public? true
        constraints one_of: [:active, :suspended]
      end
      """)
      |> ResourceIgniter.add_new_identity(
        tenant,
        :unique_slug,
        "identity :unique_slug, [:slug], pre_check?: true"
      )
      |> to_tenant(tenant)
      |> then(&if(igniter.args.options[:units], do: units(&1), else: &1))
    end

    # A unidade é dado do tenant: gerada como resource de tenant.
    defp units(igniter) do
      unit = Module.concat([Gen.prefix(igniter), Platform, Unit])
      {exists?, igniter} = Gen.exists?(igniter, unit)

      igniter
      |> Config.configure_new("config.exs", :hidra, [:unit_resource], unit)
      |> then(fn igniter ->
        if exists?,
          do: igniter,
          else:
            Igniter.compose_task(igniter, "hidra.gen.resource", [
              "Platform.Unit",
              "--attrs",
              "name:string:required",
              "--tenant",
              "--label",
              "unidades",
              "--yes"
            ])
      end)
    end

    # `Ash.ToTenant`: o struct do tenant pode ser passado como `tenant:` e vira o id.
    defp to_tenant(igniter, tenant) do
      if Gen.source(igniter, tenant) =~ "Ash.ToTenant" do
        igniter
      else
        ProjectModule.find_and_update_module!(igniter, tenant, fn zipper ->
          {:ok,
           Common.add_code(zipper, """
           defimpl Ash.ToTenant do
             def to_tenant(%{id: id}, _resource), do: id
           end
           """)}
        end)
      end
    end
  end
end
