if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Integration do
    @shortdoc "Cria um módulo de integração: resource só de generic actions, com permissão e teste"
    @moduledoc """
    Cria um módulo de integração (fase 5b, `docs/spec/10-modulos.md`): a forma de pôr no projeto
    lógica que não é um registro, inclusive chamadas a serviços externos, só com peças do Ash
    (guias Generic Actions e Reactor).

        mix hidra.gen.integration Integracoes.Correio --actions enviar,consultar --permission correio_usar --yes
        mix hidra.gen.integration Integracoes.Pagamento --actions cobrar --permission pagamentos --reactor --yes
        mix hidra.gen.integration Integracoes.Cep --actions buscar --public --yes

    Gera:

      * o resource sem data layer, só com generic actions (`action :<nome>, :map`, argumento
        `input`), cada uma devolvendo o próprio `input` até o projeto escrever o corpo do `run`;
      * com o módulo rbac, `use Hidra.Resource` e o bloco `permissions` (`--permission p`, criada
        no catálogo se faltar, ou `--public`); sem ele, policy Ash que exige ator;
      * com `--reactor`, um Reactor por action (`<Resource>.<Action>Reactor`), chamado por
        `run reactor(...)`: um passo com `undo`, para desfazer no serviço externo o que já foi feito
        quando um passo seguinte falha;
      * `define :<action>_<singular>, action: :<action>, args: [:input]` no domain;
      * com o módulo ratelimit, `--rate-limit 30/min` limita as chamadas de cada operação (serviço
        pago, envio em massa);
      * o teste em `test/<app>/<domain>/<singular>_test.exs`: quem pode chama e recebe o
        resultado, quem não pode é recusado (com `--public`, chama sem ator).

    Erro do serviço externo volta como `{:error, ...}` do `run` (vira erro da action, legível para
    o front e para o agente). Trabalho que precisa ser durável (fila, retentativa) vai para o
    AshOban, chamando a action. Idempotente: o que já existe fica como está.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Project.Module, as: ProjectModule
    alias Mix.Tasks.Hidra.Gen.Domain

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:resource],
        schema: [
          actions: :string,
          permission: :string,
          public: :boolean,
          reactor: :boolean,
          rate_limit: :string,
          yes: :boolean
        ],
        aliases: [y: :yes],
        composes: ["hidra.gen.domain", "hidra.gen.permission"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      opts = igniter.args.options
      resource = Domain.module(igniter, igniter.args.positional.resource)
      domain = resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
      {_plural, singular} = Gen.names(resource)
      actions = parse_actions(opts[:actions])
      rbac? = Gen.hooks(igniter, :gen_action, 2) != []

      ctx = %{
        resource: resource,
        domain: domain,
        singular: singular,
        actions: actions,
        rbac?: rbac?,
        reactor?: opts[:reactor] == true,
        public?: opts[:public] == true,
        opts: opts
      }

      case check(ctx) do
        :ok -> generate(igniter, ctx)
        {:error, message} -> Igniter.add_issue(igniter, message)
      end
    end

    defp parse_actions(nil), do: []

    defp parse_actions(csv),
      do:
        csv
        |> String.split(",", trim: true)
        |> Enum.map(&(&1 |> String.trim() |> String.to_atom()))

    defp check(%{actions: []}),
      do:
        {:error,
         "Informe as operações: --actions enviar,consultar (cada uma vira uma generic action)."}

    defp check(%{rbac?: true, opts: opts}) do
      if opts[:permission] || opts[:public],
        do: :ok,
        else:
          {:error,
           "Informe quem pode chamar: --permission <nome> (criada no catálogo se faltar) ou --public " <>
             "(rbac/every-action-covered exige toda action no bloco permissions)."}
    end

    defp check(%{opts: opts}) do
      if opts[:permission] || opts[:public],
        do:
          {:error,
           "--permission e --public são do módulo rbac, que não está ligado; sem elas, as operações " <>
             "exigem ator (policy Ash)."},
        else: :ok
    end

    defp generate(igniter, ctx) do
      {exists?, igniter} = Gen.exists?(igniter, ctx.resource)

      igniter
      |> Igniter.compose_task("hidra.gen.domain", [inspect(ctx.domain), "--yes"])
      |> then(&if(exists?, do: &1, else: create_resource(&1, ctx)))
      |> Ash.Domain.Igniter.add_resource_reference(ctx.domain, ctx.resource)
      |> reactors(ctx)
      |> access(ctx)
      |> defines(ctx)
      |> rate_limits(ctx)
      |> create_test(ctx)
    end

    defp create_resource(igniter, ctx) do
      ProjectModule.create_module(igniter, ctx.resource, """
      @moduledoc \"\"\"
      Módulo de integração (#{Enum.map_join(ctx.actions, ", ", &"`#{&1}`")}): só generic actions, sem
      data layer. Cada operação recebe `input` (mapa) e devolve `{:ok, resultado}` ou
      `{:error, motivo}`; o corpo de cada `run` é do projeto.
      \"\"\"

      #{use_line(ctx)}

      actions do
      #{Enum.map_join(ctx.actions, "\n", &action(ctx, &1))}
      end
      #{plain_policies(ctx)}
      """)
    end

    defp use_line(%{rbac?: true} = ctx), do: "use Hidra.Resource, domain: #{inspect(ctx.domain)}"

    defp use_line(ctx),
      do: "use Ash.Resource, domain: #{inspect(ctx.domain)}, authorizers: [Ash.Policy.Authorizer]"

    defp action(%{reactor?: true} = ctx, name) do
      """
        action #{inspect(name)}, :map do
          argument :input, :map, allow_nil?: false
          run reactor(#{inspect(reactor_module(ctx, name))})
        end
      """
    end

    defp action(_ctx, name) do
      """
        action #{inspect(name)}, :map do
          argument :input, :map, allow_nil?: false
          run fn input, _context -> {:ok, input.arguments.input} end
        end
      """
    end

    defp plain_policies(%{rbac?: true}), do: ""

    defp plain_policies(_ctx) do
      """

      policies do
        policy action_type(:action) do
          authorize_if actor_present()
        end
      end
      """
    end

    defp reactor_module(ctx, name),
      do: Module.concat(ctx.resource, "#{Macro.camelize(to_string(name))}Reactor")

    defp reactors(igniter, %{reactor?: false}), do: igniter

    defp reactors(igniter, ctx) do
      Enum.reduce(ctx.actions, igniter, fn name, igniter ->
        module = reactor_module(ctx, name)
        {exists?, igniter} = Gen.exists?(igniter, module)

        if exists?,
          do: igniter,
          else: ProjectModule.create_module(igniter, module, reactor_body(ctx, name))
      end)
    end

    defp reactor_body(ctx, name) do
      """
      @moduledoc \"\"\"
      Passos da operação `#{name}` de `#{inspect(ctx.resource)}` (guia Reactor do Ash). Cada passo
      que muda algo num serviço externo tem `undo`: se um passo seguinte falha, o Reactor desfaz
      o que já foi feito, na ordem inversa. A action roda este Reactor com `run reactor(...)`.
      \"\"\"

      use Reactor

      input :input

      step :executar do
        argument :input, input(:input)
        run fn %{input: input}, _context -> {:ok, input} end
        undo fn _result, _arguments, _context -> :ok end
      end

      return :executar
      """
    end

    defp access(igniter, %{rbac?: false}), do: igniter

    defp access(igniter, ctx) do
      hooks = Gen.hooks(igniter, :gen_action, 2)

      for name <- ctx.actions, hook <- hooks, reduce: igniter do
        igniter ->
          hook_ctx = %{resource: ctx.resource, name: name, opts: ctx.opts}
          run_hook(hook, igniter, hook_ctx)
      end
    end

    defp run_hook(hook, igniter, hook_ctx) do
      case hook.gen_action(igniter, hook_ctx) do
        {:error, message} -> Igniter.add_issue(igniter, message)
        igniter -> igniter
      end
    end

    defp rate_limits(igniter, ctx) do
      Enum.reduce(ctx.actions, igniter, &rate_limit(&2, ctx.resource, &1, ctx.opts[:rate_limit]))
    end

    defp rate_limit(igniter, resource, name, text) do
      case Gen.add_rate_limit(igniter, resource, name, text) do
        {:error, message} -> Igniter.add_issue(igniter, message)
        igniter -> igniter
      end
    end

    defp defines(igniter, ctx) do
      Enum.reduce(ctx.actions, igniter, fn name, igniter ->
        Gen.add_define(
          igniter,
          ctx.domain,
          ctx.resource,
          :"#{name}_#{ctx.singular}",
          "define :#{name}_#{ctx.singular}, action: #{inspect(name)}, args: [:input]"
        )
      end)
    end

    defp create_test(igniter, ctx) do
      app = Igniter.Project.Application.app_name(igniter)
      domain_dir = ctx.domain |> Module.split() |> List.last() |> Macro.underscore()
      {use_case, igniter} = Gen.use_case(igniter)
      [first | _] = ctx.actions

      Igniter.create_new_file(
        igniter,
        "test/#{app}/#{domain_dir}/#{ctx.singular}_test.exs",
        """
        defmodule #{inspect(ctx.resource)}Test do
          @moduledoc false
          #{use_case}

          alias #{inspect(ctx.domain)}

          #{actors(ctx)}

          #{tests(ctx, first)}
        end
        """,
        on_exists: :skip
      )
    end

    defp actors(%{rbac?: true, public?: true}), do: ""

    defp actors(%{rbac?: true, opts: opts}) do
      """
      defp allowed, do: %{id: Ash.UUID.generate(), role: %{permissions: [:#{opts[:permission]}]}}
        defp denied, do: %{id: Ash.UUID.generate(), role: %{permissions: []}}
      """
    end

    defp actors(_ctx) do
      """
      defp allowed, do: %{id: Ash.UUID.generate()}
        defp denied, do: nil
      """
    end

    defp tests(%{rbac?: true, public?: true} = ctx, first) do
      call = "#{short(ctx.domain)}.#{first}_#{ctx.singular}(%{\"ok\" => true}"

      """
      test "#{first}: operação pública, sem ator" do
          assert {:ok, %{"ok" => true}} = #{call}, actor: nil)
        end
      """
    end

    defp tests(ctx, first) do
      call = "#{short(ctx.domain)}.#{first}_#{ctx.singular}(%{\"ok\" => true}"

      """
      test "#{first}: quem pode chama e recebe o resultado" do
          assert {:ok, %{"ok" => true}} = #{call}, actor: allowed())
        end

        test "#{first}: quem não pode é recusado" do
          assert {:error, %Ash.Error.Forbidden{}} = #{call}, actor: denied())
        end
      """
    end

    defp short(module), do: module |> Module.split() |> List.last()
  end
end
