if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Audit do
    @shortdoc "Liga a auditoria (AshPaperTrail) num resource"

    @moduledoc """
    Liga a auditoria num resource com o AshPaperTrail (`docs/spec/08-admin.md`):

        mix hidra.gen.audit Invitations.Invitation --yes

    No resource, a extensão `AshPaperTrail.Resource` e o bloco:

        paper_trail do
          change_tracking_mode :changes_only        # só o que mudou
          store_action_name? true                    # qual action fez a mudança
          ignore_attributes [:inserted_at, :updated_at]
          sensitive_attributes :redact               # segredo: sabe que mudou, não o valor
          apply_can_read_policy? true                # histórico só para quem lê o registro
          reference_source? false                    # o histórico sobrevive à exclusão
          belongs_to_actor :user, MeuApp.Accounts.User, domain: MeuApp.Accounts
        end

    No domain, a extensão `AshPaperTrail.Domain` com `include_versions? true`. Gera o teste: criar
    e editar com um ator deixa versões ligadas a ele. O `hidra.gen.admin` mostra o histórico no
    detalhe de um resource auditado. Só edita código (não precisa do projeto compilado), então
    cabe num `hidra.plan` logo depois do `hidra.gen.resource`. Idempotente.

    Precisa do `ash_paper_trail` (`mix igniter.install ash_paper_trail`).
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.Common
    alias Igniter.Project.Deps
    alias Igniter.Project.Module, as: ProjectModule
    alias Mix.Tasks.Hidra.Gen.Domain

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:resource],
        schema: [yes: :boolean],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      resource = Domain.module(igniter, igniter.args.positional.resource)
      domain = resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
      app = Gen.prefix(igniter)

      cond do
        not Deps.has_dep?(igniter, :ash_paper_trail) ->
          Igniter.add_issue(
            igniter,
            "Falta o ash_paper_trail. Rode `mix igniter.install ash_paper_trail` antes."
          )

        Gen.source(igniter, resource) == "" ->
          Igniter.add_issue(
            igniter,
            "#{inspect(resource)} não existe. Crie com `mix hidra.gen.resource #{inspect(resource)} --yes`."
          )

        true ->
          igniter
          |> audit_resource(resource, app)
          |> audit_domain(domain)
          |> create_test(resource, app)
      end
    end

    defp audit_resource(igniter, resource, app) do
      source = Gen.source(igniter, resource)
      base = if source =~ "use Hidra.Resource", do: Hidra.Resource, else: Ash.Resource

      igniter =
        if source =~ "AshPaperTrail.Resource",
          do: igniter,
          else:
            Spark.Igniter.add_extension(
              igniter,
              resource,
              base,
              :extensions,
              AshPaperTrail.Resource
            )

      if Regex.match?(~r/^\s*paper_trail\s+do\b/m, source) do
        igniter
      else
        Ash.Resource.Igniter.add_block(igniter, resource, :paper_trail, """
        change_tracking_mode :changes_only
        store_action_name? true
        ignore_attributes [:inserted_at, :updated_at]
        sensitive_attributes :redact
        apply_can_read_policy? true
        reference_source? false
        belongs_to_actor :user, #{inspect(Module.concat(app, Accounts.User))}, domain: #{inspect(Module.concat(app, Accounts))}
        """)
      end
    end

    defp audit_domain(igniter, domain) do
      source = Gen.source(igniter, domain)

      igniter =
        if source =~ "AshPaperTrail.Domain",
          do: igniter,
          else:
            Spark.Igniter.add_extension(
              igniter,
              domain,
              Ash.Domain,
              :extensions,
              AshPaperTrail.Domain
            )

      if Regex.match?(~r/^\s*paper_trail\s+do\b/m, source) do
        igniter
      else
        ProjectModule.find_and_update_module!(igniter, domain, fn zipper ->
          {:ok, Common.add_code(zipper, "paper_trail do\n  include_versions? true\nend")}
        end)
      end
    end

    defp create_test(igniter, resource, app) do
      {_plural, singular} = Gen.names(resource)
      short = resource |> Module.split() |> List.last()

      Igniter.create_new_file(
        igniter,
        ProjectModule.proper_location(
          igniter,
          Module.concat([inspect(resource) <> "AuditTest"]),
          :test
        ),
        """
        defmodule #{inspect(resource)}AuditTest do
          @moduledoc false
          # Gerado pelo `mix hidra.gen.audit`: cada mudança deixa uma versão com quem a fez.
          use ExUnit.Case, async: false

          alias #{inspect(resource)}

          @system Hidra.Access.system_actor()

          defp user! do
            Ash.Seed.seed!(#{inspect(Module.concat(app, Accounts.User))}, %{
              email: "auditor\#{System.unique_integer([:positive])}@x.com",
              realm: :backoffice
            })
          end

          test "criar e editar deixam versões ligadas ao ator" do
            user = user!()
            actor = Map.put(user, :role, %{permissions: [:internal_owner]})
            input = #{short} |> Ash.Generator.action_input(:create) |> Enum.at(0)

            #{singular} =
              #{short}
              |> Ash.Changeset.for_create(:create, input, actor: actor)
              |> Ash.create!()

            changes = #{singular} |> Ash.Generator.action_input(:update) |> Enum.at(0)

            #{singular}
            |> Ash.Changeset.for_update(:update, changes, actor: actor)
            |> Ash.update!()

            versions =
              #{singular}
              |> Ash.load!(:paper_trail_versions, actor: @system)
              |> Map.fetch!(:paper_trail_versions)

            assert [_ | _] = versions
            assert Enum.all?(versions, &(&1.user_id == user.id))
            assert Enum.any?(versions, &(&1.version_action_name == :create))
          end
        end
        """,
        on_exists: :skip
      )
    end
  end
end
