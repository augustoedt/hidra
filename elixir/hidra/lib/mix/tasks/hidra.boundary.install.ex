if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Boundary.Install do
    @shortdoc "Liga o Boundary: a web enxerga só os domains"

    @moduledoc """
    Liga a fronteira da web com o Boundary ([ADR 0013], `docs/spec/05-lint-e-check.md`):

        mix hidra.boundary.install --yes

    * dependência `boundary` e o compilador `:boundary` no `mix.exs`;
    * `MeuApp`: `use Boundary, deps: [], exports: [...]` com os domains de `:ash_domains`, o
      `Scope`, o `User` e o catálogo de permissões (o router do AshAuthentication.Phoenix e as
      telas do admin referenciam os dois);
    * `MeuAppWeb`: `use Boundary, deps: [MeuApp], exports: [Endpoint]`;
    * `MeuApp.Application`: fronteira de topo (`top_level?: true`), que depende das duas;
    * os senders de email do AshAuthentication (`MeuApp.Accounts.User.Senders.*`): fronteira
      própria e não checada, porque montam o link do email com as rotas da web.

    Módulo que já usa Boundary não é alterado. O `hidra.install` chama esta task; o
    `hidra.gen.domain` e o `hidra.gen.resource` acrescentam o domain novo às exports.
    Idempotente.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.Common
    alias Igniter.Code.List, as: CodeList
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Deps, MixProject}
    alias Igniter.Project.Module, as: ProjectModule

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{group: :hidra, schema: [yes: :boolean], aliases: [y: :yes]}
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      app = Gen.prefix(igniter)
      web = Phoenix.web_module(igniter)
      {web?, igniter} = Gen.exists?(igniter, web)
      {domains, igniter} = domains(igniter)

      # Só exporta o que existe: sem rbac não há `Access.Permission`; sem accounts, nem `User`.
      {extras, igniter} =
        ["Scope", "Accounts.User", "Access.Permission"]
        |> Enum.reduce({[], igniter}, fn name, {acc, igniter} ->
          case Gen.exists?(igniter, Module.concat(app, name)) do
            {true, igniter} -> {acc ++ [name], igniter}
            {false, igniter} -> {acc, igniter}
          end
        end)

      exports = Enum.map(domains, &relative(&1, app)) ++ extras

      igniter
      |> add_boundary_dep()
      |> add_compiler()
      |> use_boundary(
        app,
        "use Boundary, deps: [], exports: [#{Enum.join(Enum.uniq(exports), ", ")}]"
      )
      |> then(
        &if(web?,
          do: use_boundary(&1, web, "use Boundary, deps: [#{inspect(app)}], exports: [Endpoint]"),
          else: &1
        )
      )
      |> use_boundary(
        Module.concat(app, Application),
        "use Boundary, top_level?: true, deps: [#{Enum.join([inspect(app)] ++ if(web?, do: [inspect(web)], else: []), ", ")}]"
      )
      |> senders(Module.concat([app, Accounts, User, Senders]))
    end

    # Dependência nova precisa do `deps.get` antes da próxima compilação: entra como task depois
    # de gravar.
    defp add_boundary_dep(igniter) do
      if Deps.has_dep?(igniter, :boundary) do
        igniter
      else
        igniter
        |> Deps.add_dep({:boundary, "~> 0.10", runtime: false})
        |> Igniter.add_task("deps.get")
      end
    end

    # Lê `:ash_domains` do config do projeto (não do VM).
    defp domains(igniter) do
      {igniter, domains} = Ash.Domain.Igniter.list_domains(igniter)
      {domains, igniter}
    end

    defp relative(module, app),
      do: module |> inspect() |> String.replace_prefix(inspect(app) <> ".", "")

    # `compilers: [:boundary | ...]`, preservando os compiladores que o projeto já tem.
    defp add_compiler(igniter) do
      MixProject.update(igniter, :project, [:compilers], &prepend_boundary/1)
    end

    defp prepend_boundary(nil), do: {:ok, {:code, quote(do: [:boundary] ++ Mix.compilers())}}

    defp prepend_boundary(zipper) do
      case Common.move_to(zipper, &CodeList.list?/1) do
        {:ok, list} -> CodeList.prepend_new_to_list(list, :boundary)
        :error -> {:ok, zipper}
      end
    end

    defp use_boundary(igniter, module, code) do
      case Gen.exists?(igniter, module) do
        {true, igniter} ->
          if Gen.source(igniter, module) =~ "use Boundary",
            do: igniter,
            else: ProjectModule.find_and_update_module!(igniter, module, &add_use(&1, code))

        {false, igniter} ->
          igniter
      end
    end

    defp add_use(zipper, code), do: {:ok, Common.add_code(zipper, code, placement: :before)}

    defp senders(igniter, namespace) do
      prefix = inspect(namespace) <> "."

      {igniter, modules} =
        ProjectModule.find_all_matching_modules(igniter, fn module, _zipper ->
          String.starts_with?(inspect(module), prefix)
        end)

      Enum.reduce(modules, igniter, fn module, igniter ->
        use_boundary(
          igniter,
          module,
          "# Ponte entre conta e web (monta o link do email com as rotas da web): fronteira\n" <>
            "# própria e não checada.\nuse Boundary, top_level?: true, check: [in: false, out: false]"
        )
      end)
    end
  end
end
