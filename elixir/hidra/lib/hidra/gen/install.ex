if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Gen.Install do
    @moduledoc """
    Peças comuns aos instaladores dos módulos do Hidra (`hidra.install`, `hidra.accounts.install`,
    `hidra.rbac.install`): contexto, criação idempotente de módulos e blocos, data layer.
    """

    alias Igniter.Project.{Config, Deps}
    alias Igniter.Project.Module, as: ProjectModule

    @doc """
    Contexto da instalação: módulos do projeto (`Access`, `Accounts`, `User`, `Scope`, `Repo`),
    realms e se o projeto usa Postgres.
    """
    def context(igniter, realms) do
      prefix = ProjectModule.module_name_prefix(igniter)

      %{
        app: Igniter.Project.Application.app_name(igniter),
        realms: realms,
        access: Module.concat(prefix, Access),
        accounts: Module.concat(prefix, Accounts),
        user: Module.concat([prefix, Accounts, User]),
        scope: Module.concat(prefix, Scope),
        repo: Module.concat(prefix, Repo),
        postgres?: Deps.has_dep?(igniter, :ash_postgres)
      }
    end

    def data_layer(%{postgres?: true, repo: repo}, table) do
      """
      ,
          data_layer: AshPostgres.DataLayer

        postgres do
          table #{inspect(table)}
          repo #{inspect(repo)}
        end
      """
      |> String.trim_trailing()
    end

    def data_layer(_ctx, _table), do: ",\n    data_layer: Ash.DataLayer.Ets"

    def pre_check(%{postgres?: true}), do: ""

    def pre_check(_), do: ", pre_check?: true"

    # Sem Postgres (ETS), a identity usa `pre_check?`, que acrescenta um hook `before_action`, e o
    # update deixa de poder ser atômico.
    def non_atomic(%{postgres?: true}), do: ""

    def non_atomic(_), do: "\n      require_atomic? false"

    def unless_exists(igniter, module, fun) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)
      if exists?, do: igniter, else: fun.(igniter)
    end

    # `add_block` do Ash sempre acrescenta; o Hidra só escreve o bloco se ele ainda não existe.
    # O bloco `changes` é conferido pela change do Hidra, porque o resource pode ter outras.
    def add_block_once(igniter, module, block, chunk) do
      marker = if block == :changes, do: "Hidra.Account.Changes.ManageProfile", else: nil

      if block_present?(igniter, module, block, marker),
        do: igniter,
        else: Ash.Resource.Igniter.add_block(igniter, module, block, chunk)
    end

    def block_present?(igniter, module, block, marker) do
      source = module_source(igniter, module)

      if marker,
        do: String.contains?(source, marker),
        else: Regex.match?(~r/^\s*#{block}\s+do\b/m, source)
    end

    def module_source(igniter, module) do
      path = ProjectModule.proper_location(igniter, module)

      # Arquivo que o Igniter ainda não abriu nesta execução está só no disco.
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> Rewrite.Source.get(source, :content)
        _ -> if File.regular?(path), do: File.read!(path), else: ""
      end
    end

    # Cria o resource e o registra no domain só quando acabou de criar: se já existia, o registro
    # também já existe. (`add_resource_reference` acha o domain pela config carregada; sem ela,
    # recriaria o domain.)
    def create_resource(igniter, module, contents, domain) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)

      if exists? do
        Igniter.add_notice(igniter, "#{inspect(module)} já existe; mantido.")
      else
        igniter
        |> ProjectModule.create_module(module, contents)
        |> Ash.Domain.Igniter.add_resource_reference(domain, module)
      end
    end

    def create_new(igniter, module, contents) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)

      if exists?,
        do: Igniter.add_notice(igniter, "#{inspect(module)} já existe; mantido."),
        else: ProjectModule.create_module(igniter, module, contents)
    end

    def add_defines(defines, igniter) do
      Enum.reduce(defines, igniter, fn {domain, resource, name, code}, igniter ->
        Hidra.Gen.Igniter.add_define(igniter, domain, resource, name, code)
      end)
    end

    def profile_module(ctx, realm),
      do: Module.concat(ctx.accounts, Macro.camelize("#{realm}_profile"))

    @doc false
    # Acrescenta os módulos a `config :hidra, :modules`, sem tirar os que já estão.
    def configure_modules(igniter, modules) do
      Enum.reduce(modules -- [:core], igniter, fn module, igniter ->
        Config.configure(igniter, "config.exs", :hidra, [:modules], [module],
          updater: &Igniter.Code.List.append_new_to_list(&1, module)
        )
      end)
    end
  end
end
