if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Resource do
    @shortdoc "Cria um resource com permissões, code interface e teste de acesso"

    @moduledoc """
    Cria um resource no padrão do Hidra.

        mix hidra.gen.resource Accounts.Invitation --attrs email:string:required,note:string --yes

    Compõe o `ash.gen.resource` (id UUID, timestamps, actions `read`, `create`, `update` e
    `destroy`, Postgres quando o projeto tem `ash_postgres`) e acrescenta:

      * a read primária paginada por offset (opcional, 25 por página);

      * `use Hidra.Resource` (authorizer e bloco `permissions` ligados);
      * as permissões `<plural>_read` e `<plural>_manage` no catálogo (`--permissions` troca o
        prefixo);
      * o bloco `permissions` (`realm`, com `--realm`, padrão o primeiro de `config :hidra, :realms`);
      * a code interface no domain: `list_<plural>`, `get_<singular>` (por id), `create_`,
        `update_` e `destroy_<singular>`;
      * o teste de acesso em `test/<app>/<domain>/<singular>_test.exs`, com entradas geradas
        pelo `Ash.Generator`.

    Atributos seguem o formato do `ash.gen.resource` (`nome:tipo[:required][:sensitive]`) e saem
    `public` (o `api/explicit-public-fields` barra os de nome de segredo). Idempotente.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Project.Deps
    alias Mix.Tasks.Hidra.Gen.Domain

    # Read primária paginada por offset, opcional: o admin e a rota index usam página; quem chama
    # sem `page:` recebe a lista inteira. Sem preparation nem filtro (`api/primary-read-plain`).
    @read """
    read :read do
      primary? true
      pagination offset?: true, required?: false, default_limit: 25
    end
    """

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:resource],
        schema: [attrs: :string, realm: :string, permissions: :string, yes: :boolean],
        aliases: [y: :yes],
        composes: ["ash.gen.resource", "hidra.gen.permission"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      resource = Domain.module(igniter, igniter.args.positional.resource)
      domain = resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
      {plural, singular} = Gen.names(resource)
      prefix = igniter.args.options[:permissions] || plural
      realm = String.to_atom(igniter.args.options[:realm] || "backoffice")
      read = :"#{prefix}_read"
      manage = :"#{prefix}_manage"

      {exists?, igniter} = Gen.exists?(igniter, resource)

      igniter
      |> then(&if(exists?, do: &1, else: create(&1, resource, igniter.args.options[:attrs])))
      |> Igniter.compose_task("hidra.gen.permission", [to_string(read), "Ver #{plural}"])
      |> Igniter.compose_task("hidra.gen.permission", [to_string(manage), "Gerenciar #{plural}"])
      |> Gen.add_permission_line(resource, "action :read, #{inspect(read)}", realm)
      |> Gen.add_permission_line(
        resource,
        "action [:create, :update, :destroy], #{inspect(manage)}",
        realm
      )
      |> add_defines(domain, resource, plural, singular)
      |> Gen.add_boundary_export(
        Gen.prefix(igniter),
        domain |> inspect() |> String.replace_prefix(inspect(Gen.prefix(igniter)) <> ".", "")
      )
      |> create_test(resource, domain, singular, read, manage)
    end

    defp create(igniter, resource, attrs) do
      args =
        [inspect(resource), "--uuid-primary-key", "id", "--timestamps"] ++
          ["--default-actions", "create,update,destroy"] ++
          attribute_args(attrs) ++
          if(Deps.has_dep?(igniter, :ash_postgres),
            do: ["--extend", "postgres"],
            else: []
          )

      igniter
      |> Igniter.compose_task("ash.gen.resource", args)
      |> Gen.use_hidra_resource(resource)
      |> Ash.Resource.Igniter.add_new_action(resource, :read, @read)
    end

    defp attribute_args(nil), do: []
    defp attribute_args(""), do: []

    defp attribute_args(attrs) do
      list =
        attrs
        |> String.split(",", trim: true)
        |> Enum.map_join(",", fn attr ->
          if attr =~ ~r/:(public|sensitive)\b/, do: attr, else: attr <> ":public"
        end)

      ["--attribute", list]
    end

    defp add_defines(igniter, domain, resource, plural, singular) do
      [
        {:"list_#{plural}", "define :list_#{plural}, action: :read"},
        {:"get_#{singular}", "define :get_#{singular}, action: :read, get_by: [:id]"},
        {:"create_#{singular}", "define :create_#{singular}, action: :create"},
        {:"update_#{singular}", "define :update_#{singular}, action: :update"},
        {:"destroy_#{singular}", "define :destroy_#{singular}, action: :destroy"}
      ]
      |> Enum.reduce(igniter, fn {name, code}, igniter ->
        Gen.add_define(igniter, domain, resource, name, code)
      end)
    end

    defp create_test(igniter, resource, domain, singular, read, manage) do
      app = Igniter.Project.Application.app_name(igniter)
      domain_dir = domain |> Module.split() |> List.last() |> Macro.underscore()
      path = "test/#{app}/#{domain_dir}/#{singular}_test.exs"
      data_case = Module.concat(Gen.prefix(igniter), DataCase)
      {data_case?, igniter} = Gen.exists?(igniter, data_case)

      use_case =
        if data_case?,
          do: "use #{inspect(data_case)}, async: true",
          else: "use ExUnit.Case, async: false"

      Igniter.create_new_file(
        igniter,
        path,
        """
        defmodule #{inspect(resource)}Test do
          @moduledoc false
          #{use_case}

          alias #{inspect(resource)}

          defp actor(permissions), do: %{id: Ash.UUID.generate(), role: %{permissions: permissions}}

          defp input, do: #{short(resource)} |> Ash.Generator.action_input(:create) |> Enum.at(0)

          defp create(actor) do
            #{short(resource)}
            |> Ash.Changeset.for_create(:create, input(), actor: actor)
            |> Ash.create()
          end

          test "sem #{manage} não cria" do
            assert {:error, %Ash.Error.Forbidden{}} = create(actor([]))
          end

          test "com #{manage} cria, e com #{read} lê" do
            assert {:ok, _} = create(actor([#{inspect(manage)}]))
            assert {:ok, [_ | _]} = Ash.read(#{short(resource)}, actor: actor([#{inspect(read)}]))
          end

          test "sem #{read} a leitura vem vazia" do
            assert {:ok, []} = Ash.read(#{short(resource)}, actor: actor([]))
          end
        end
        """,
        on_exists: :skip
      )
    end

    defp short(resource), do: resource |> Module.split() |> List.last()
  end
end
