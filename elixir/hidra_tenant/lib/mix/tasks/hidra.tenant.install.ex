if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Tenant.Install do
    @shortdoc "Instala o módulo tenant: o resource de tenant e as regras tenant/*"

    @moduledoc """
    Instala o módulo `tenant` do Hidra (ADR 0006, ADR 0022):

        mix hidra.tenant.install --yes

    Gera o domain `Platform` com o resource `Tenant` (`name`, `slug` único, `status`), grava
    `config :hidra, tenant_resource:` e liga o módulo em `config :hidra, modules`. Com `--units`,
    gera também `Platform.Unit`, a unidade dentro do tenant (filial, setor): conta com unidade só
    alcança a própria (`hidra.gen.resource ... --tenant --unit`).

    Com o `accounts` instalado, a conta (`User`) e os perfis passam a ter tenant
    (`multitenancy global? true`: a conta da plataforma não tem tenant), o email fica único entre
    todos os tenants (uma conta é de um tenant só; ADR 0006), e as contas dos realms de tenant
    (`--tenant-realms`, padrão `product`) exigem tenant. Com o `rbac`, os papéis também: os da
    plataforma ficam sem tenant, e os papéis do sistema dos realms de tenant são criados em cada
    tenant novo (`Seeds.run_tenant/1`). O scope da requisição leva o tenant da conta. Depois, todo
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
        schema: [units: :boolean, tenant_realms: :csv, yes: :boolean],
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
      |> accounts(tenant, tenant_realms(igniter))
      |> then(&if(igniter.args.options[:units], do: units(&1), else: &1))
    end

    defp tenant_realms(igniter) do
      case igniter.args.options[:tenant_realms] do
        value when value in [nil, []] -> [:product]
        value -> Enum.map(value, &String.to_atom/1)
      end
    end

    # Conta, perfis, token e papéis com tenant, quando o accounts (e o rbac) estão no projeto.
    defp accounts(igniter, tenant, realms) do
      prefix = Gen.prefix(igniter)
      user = Module.concat([prefix, Accounts, User])

      if Gen.source(igniter, user) =~ "Hidra.Dsl.Account" do
        role = Module.concat([prefix, Access, Role])
        {rbac?, igniter} = Gen.exists?(igniter, role)

        igniter
        |> Config.configure_new("config.exs", :hidra, [:tenant_realms], realms)
        |> global_tenant(user, tenant, public?: true)
        |> email_all_tenants(user)
        |> require_tenant(user, realms)
        |> then(
          &Enum.reduce(profiles(&1, user), &1, fn profile, igniter ->
            global_tenant(igniter, profile, tenant)
          end)
        )
        |> declare_global(
          Module.concat([prefix, Accounts, Token]),
          "ADR-0022 (Hidra): o token de sessão vale fora do tenant"
        )
        |> then(
          &if(rbac?,
            do:
              &1
              |> global_tenant(role, tenant)
              |> seed_roles(tenant, Module.concat([prefix, Access, Seeds])),
            else: &1
          )
        )
      else
        igniter
      end
    end

    # `multitenancy global? true`: sem tenant, a plataforma; com tenant, o do registro. As policies
    # de tenant do ator impedem a conta de um tenant de alcançar outro (tenant/global-needs-policy).
    defp global_tenant(igniter, resource, tenant, opts \\ []) do
      source = Gen.source(igniter, resource)

      if source == "" or Regex.match?(~r/^\s*multitenancy\s+do\b/m, source) do
        igniter
      else
        public = if opts[:public?], do: ", public?: true", else: ""

        igniter
        |> ResourceIgniter.add_block(resource, :multitenancy, """
        strategy :attribute
        attribute :tenant_id
        global? true
        """)
        |> ResourceIgniter.add_new_relationship(
          resource,
          :tenant,
          "belongs_to :tenant, #{inspect(tenant)}#{public}"
        )
        |> ResourceIgniter.add_block(resource, :policies, """
        # Tenant: conta com tenant só alcança o próprio; conta sem tenant (a plataforma), todos.
        policy action_type(:create) do
          authorize_if Hidra.Tenancy.Checks.ActorTenant
        end

        policy action_type([:read, :update, :destroy]) do
          authorize_if expr(is_nil(^actor(:tenant_id)))
          authorize_if expr(tenant_id == ^actor(:tenant_id))
        end
        """)
      end
    end

    # Uma conta é de um tenant só (ADR 0006): o email identifica a conta em todos os tenants, e o
    # login acha a conta sem saber o tenant.
    defp email_all_tenants(igniter, user) do
      igniter
      |> declare(
        user,
        "all_tenants unique_email: \"ADR-0006 (Hidra): uma conta é de um tenant só\"",
        "all_tenants"
      )
      |> replace(
        user,
        ~r/identity\(?:unique_email, \[:email\]\)?(?!,)/,
        "identity :unique_email, [:email], all_tenants?: true"
      )
    end

    defp require_tenant(igniter, user, realms) do
      if Gen.source(igniter, user) =~ "TenantRequired",
        do: igniter,
        else:
          ResourceIgniter.add_block(
            igniter,
            user,
            :validations,
            "validate {Hidra.Tenancy.Validations.TenantRequired, realms: #{inspect(realms)}}\n"
          )
    end

    defp profiles(igniter, user) do
      ~r/profile\(?\s*:\w+,\s*([A-Z][\w.]*)/
      |> Regex.scan(Gen.source(igniter, user))
      |> Enum.map(fn [_, module] -> Module.concat([module]) end)
    end

    defp declare_global(igniter, resource, reason),
      do: declare(igniter, resource, "global #{inspect(reason)}", "global")

    # Uma linha no bloco `tenancy` (com a extensão `Hidra.Dsl.Tenancy`), se ainda não estiver lá.
    defp declare(igniter, resource, line, key) do
      source = Gen.source(igniter, resource)

      if source == "" or source =~ ~r/^\s*#{key}[\s(]/m do
        igniter
      else
        igniter
        |> Spark.Igniter.add_extension(resource, Ash.Resource, :extensions, Hidra.Dsl.Tenancy)
        |> ResourceIgniter.add_block(resource, :tenancy, line <> "\n")
      end
    end

    # Os papéis do sistema dos realms de tenant nascem com cada tenant.
    defp seed_roles(igniter, tenant, seeds) do
      if Gen.source(igniter, tenant) =~ "run_tenant" do
        igniter
      else
        ResourceIgniter.add_block(igniter, tenant, :changes, """
        change after_action(fn _changeset, tenant, _context ->
                 :ok = #{inspect(seeds)}.run_tenant(tenant.id)
                 {:ok, tenant}
               end),
               on: [:create]
        """)
      end
    end

    defp replace(igniter, module, regex, replacement) do
      path = Igniter.Project.Module.proper_location(igniter, module)

      Igniter.update_elixir_file(igniter, path, fn zipper ->
        source = zipper |> Sourceror.Zipper.topmost_root() |> Sourceror.to_string()
        new = Regex.replace(regex, source, replacement, global: false)

        if new == source,
          do: {:ok, zipper},
          else: {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
      end)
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
      |> unit_identity(unit)
      |> unit_on_account(unit)
    end

    # A chave composta `(unit_id, tenant_id)` dos resources com unidade precisa de um índice único
    # em exatamente essas colunas: identity em `[:id]` num resource multitenant já inclui o tenant.
    defp unit_identity(igniter, unit) do
      ResourceIgniter.add_new_identity(
        igniter,
        unit,
        :unique_id_in_tenant,
        "identity :unique_id_in_tenant, [:id]"
      )
    end

    # A conta pode ficar presa a uma unidade (sem unidade, alcança o tenant todo).
    defp unit_on_account(igniter, unit) do
      user = Module.concat([Gen.prefix(igniter), Accounts, User])

      if Gen.source(igniter, user) =~ "Hidra.Dsl.Account",
        do:
          ResourceIgniter.add_new_relationship(
            igniter,
            user,
            :unit,
            "belongs_to :unit, #{inspect(unit)}, public?: true"
          ),
        else: igniter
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
