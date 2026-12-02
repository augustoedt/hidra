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
        prefixo), descritas como "Ver <label>" e "Gerenciar <label>", e a área com o nome
        `--label` na tela de perfis de acesso (sem `--label`, o plural do módulo, em inglês:
        `--label convites` para `Invitation`);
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
        schema: [
          attrs: :string,
          realm: :string,
          permissions: :string,
          label: :string,
          api: :boolean,
          rpc: :boolean,
          tenant: :boolean,
          unit: :boolean,
          global: :string,
          yes: :boolean
        ],
        aliases: [y: :yes],
        composes: ["hidra.gen.domain", "ash.gen.resource", "hidra.gen.permission"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      resource = Domain.module(igniter, igniter.args.positional.resource)
      domain = resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
      {plural, singular} = Gen.names(resource)
      {exists?, igniter} = Gen.exists?(igniter, resource)

      ctx = %{
        resource: resource,
        domain: domain,
        plural: plural,
        singular: singular,
        short: resource |> Module.split() |> List.last(),
        realm: String.to_atom(igniter.args.options[:realm] || "backoffice"),
        permissions: igniter.args.options[:permissions] || plural,
        label: igniter.args.options[:label] || plural,
        created?: not exists?,
        options: igniter.args.options,
        test_tenant: nil,
        test_setup: "",
        input_extra: "%{}",
        extra_tests: ""
      }

      # Domain novo nasce pelo hidra.gen.domain (com `Hidra.Domain`, que roda as regras de domain);
      # o ash.gen.resource sozinho o criaria sem a extensão.
      igniter
      |> Igniter.compose_task("hidra.gen.domain", [inspect(domain), "--yes"])
      |> then(fn igniter ->
        if exists?,
          do: igniter,
          else:
            igniter
            |> create(resource, igniter.args.options[:attrs])
            |> Gen.add_moduledoc(
              resource,
              "Resource #{ctx_short(resource)} (gerado pelo hidra.gen.resource)."
            )
      end)
      |> add_defines(domain, resource, plural, singular)
      |> Gen.add_boundary_export(
        Gen.prefix(igniter),
        domain |> inspect() |> String.replace_prefix(inspect(Gen.prefix(igniter)) <> ".", "")
      )
      |> context(ctx)
    end

    # Opção do gerador → módulo que a implementa.
    @flag_modules [api: :api, rpc: :typescript, tenant: :tenant, unit: :tenant, global: :tenant]

    # Módulos que mudam o resource antes do acesso (o tenant); `--tenant`/`--global` sem o
    # módulo tenant é erro.
    defp context(igniter, ctx) do
      enabled = Gen.enabled_modules(igniter)

      missing =
        for {flag, module} <- @flag_modules,
            ctx.options[flag],
            module not in enabled,
            uniq: true,
            do: module

      if missing == [] do
        igniter
        |> Gen.hooks(:gen_context, 2)
        |> Enum.reduce_while({igniter, ctx}, &run_context/2)
        |> then(fn
          {igniter, :error} -> igniter
          {igniter, ctx} -> access(igniter, ctx)
        end)
      else
        Igniter.add_issue(
          igniter,
          "Opção de módulo não ligado (#{Enum.join(missing, ", ")}): " <>
            Enum.map_join(missing, "; ", &"mix hidra.install --with #{&1} --yes") <> "."
        )
      end
    end

    defp run_context(hook, {igniter, ctx}) do
      case hook.gen_context(igniter, ctx) do
        {:error, message} -> {:halt, {Igniter.add_issue(igniter, message), :error}}
        {igniter, ctx} -> {:cont, {igniter, ctx}}
      end
    end

    # Quem decide o acesso é o módulo que implementa `gen_resource` (o rbac); sem ele, policy Ash
    # comum: precisa de ator.
    defp access(igniter, ctx) do
      case Gen.hooks(igniter, :gen_resource, 2) do
        [] -> plain_access(igniter, ctx)
        hooks -> Enum.reduce(hooks, igniter, & &1.gen_resource(&2, ctx))
      end
    end

    defp plain_access(igniter, ctx) do
      source = Gen.source(igniter, ctx.resource)

      igniter
      |> then(fn igniter ->
        if source =~ "Ash.Policy.Authorizer",
          do: igniter,
          else:
            Spark.Igniter.add_extension(
              igniter,
              ctx.resource,
              Ash.Resource,
              :authorizers,
              Ash.Policy.Authorizer
            )
      end)
      |> then(fn igniter ->
        if source =~ "actor_present()",
          do: igniter,
          else:
            Ash.Resource.Igniter.add_block(igniter, ctx.resource, :policies, """
            policy always() do
              authorize_if actor_present()
            end
            """)
      end)
      |> Gen.create_resource_test(ctx, """
      defp writer, do: %{id: Ash.UUID.generate()}

      test "sem ator não cria" do
        assert {:error, %Ash.Error.Forbidden{}} = create(nil)
      end

      test "com ator cria e lê" do
        actor = %{id: Ash.UUID.generate()}
        assert {:ok, _} = create(actor)
        assert {:ok, [_ | _]} = Ash.read(#{ctx.short}, opts(actor))
      end
      """)
    end

    defp ctx_short(resource), do: resource |> Module.split() |> List.last()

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
  end
end
