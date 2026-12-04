if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Rbac.Install do
    @shortdoc "Instala o módulo rbac: perfis de acesso, catálogo de permissões e policies"

    @moduledoc """
    Instala o módulo `rbac` do Hidra (ADR 0021), sobre o `accounts`:

        mix hidra.rbac.install --yes

    Gera o catálogo de permissões, os perfis de acesso (`Role`) e os seeds; liga o bloco
    `permissions` e o papel no `User`, o `Hidra.Access.Plug` no router e os testes de acesso.
    Precisa do `accounts` instalado. Normalmente chamado pelo `mix hidra.install --with rbac`.
    """

    use Igniter.Mix.Task

    import Hidra.Gen.Install

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.Config
    alias Igniter.Project.Module, as: ProjectModule

    # Actions que o AshAuthentication chama no fluxo de login: entram como `internal` (ADR 0017).
    @login_actions ~w(get_by_subject get_by_email register_with_password sign_in_with_password
                      sign_in_with_token request_password_reset_token reset_password_with_token
                      register_with_google confirm log_out_everywhere
                      sign_in_with_remember_me)a

    # Actions que a própria conta faz sobre si mesma (bloco `permissions`, `own`).
    @own_actions [:change_password]

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [realms: :csv, password: :boolean, yes: :boolean],
        aliases: [y: :yes],
        composes: ["ash.gen.domain", "ash.extend"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      realms =
        case igniter.args.options[:realms] do
          value when value in [nil, []] -> ["backoffice", "product"]
          value -> value
        end
        |> Enum.map(&String.to_atom/1)

      ctx = igniter |> context(realms) |> Map.put(:rbac?, true)

      if module_source(igniter, ctx.user) =~ "Hidra.Dsl.Account" do
        igniter
        |> configure_rbac(ctx)
        |> install_access(ctx)
        |> Igniter.compose_task("ash.extend", [inspect(ctx.user), "Hidra.Dsl.Permissions"])
        |> add_role_to_account(ctx)
        |> add_permissions_block(ctx)
        |> add_role_interfaces(ctx)
        |> wire_router(ctx)
        |> create_access_test(ctx, igniter.args.options[:password] != false)
        |> dev_owner_seed(ctx, igniter.args.options[:password] != false)
        |> configure_modules([:rbac])
      else
        Igniter.add_issue(
          igniter,
          "O rbac precisa do accounts: #{inspect(ctx.user)} não tem o bloco `account`. " <>
            "Rode `mix hidra.install --with rbac --yes` (instala os dois)."
        )
      end
    end

    # RBAC: catálogo, base resource com policies e leitura negada como lista vazia.
    defp configure_rbac(igniter, ctx) do
      igniter
      |> Config.configure_new(
        "config.exs",
        :hidra,
        [:permission_catalog],
        Module.concat(ctx.access, Permission)
      )
      |> Config.configure(
        "config.exs",
        ctx.app,
        [:base_resources],
        [Hidra.Resource],
        updater: &Igniter.Code.List.prepend_new_to_list(&1, Hidra.Resource)
      )
      |> Config.configure_new(
        "config.exs",
        :ash,
        [:policies, :no_filter_static_forbidden_reads?],
        false
      )
    end

    defp install_access(igniter, ctx) do
      igniter
      |> unless_exists(
        ctx.access,
        &Igniter.compose_task(&1, "ash.gen.domain", [inspect(ctx.access)])
      )
      |> Igniter.compose_task("ash.extend", [inspect(ctx.access), "Hidra.Domain"])
      |> create_new(Module.concat(ctx.access, Permission), permission_module())
      |> create_resource(Module.concat(ctx.access, Role), role_module(ctx), ctx.access)
      |> create_new(
        Module.concat(ctx.access, Seeds),
        seeds_module(ctx, igniter.args.options[:password] != false)
      )
    end

    defp permission_module do
      """
      @moduledoc \"\"\"
      Catálogo de permissões do projeto (fechado: permissão nova entra por código e revisão).
      `internal_owner` e `system` são reservadas: não vão para papéis editáveis.
      \"\"\"
      use Ash.Type.Enum,
        values: [
          users_read: "Ver usuários",
          users_manage: "Gerenciar usuários",
          roles_manage: "Gerenciar perfis de acesso",
          internal_owner: "Dono do sistema (reservada)",
          system: "Ator de sistema (reservada)"
        ]

      # Nome de cada área (prefixo da permissão) na tela de perfis de acesso.
      @areas [users: "Usuários", roles: "Perfis de acesso"]

      @doc "Nome da área de permissões (o prefixo: users em users_read); sem nome, o próprio prefixo."
      @spec area(String.t()) :: String.t()
      def area(prefix),
        do: Enum.find_value(@areas, prefix, fn {key, name} -> to_string(key) == prefix && name end)
      """
    end

    defp role_module(ctx) do
      """
      @moduledoc "Papel: conjunto editável de permissões de um realm."
      use Hidra.Resource,
        domain: #{inspect(ctx.access)}#{data_layer(ctx, "roles")}

      attributes do
        uuid_primary_key :id
        # Texto, não átomo: papel criado pela tela tem chave nova, e átomo vindo de entrada do
        # usuário não é coletado pela VM.
        attribute :key, :string,
          allow_nil?: false,
          public?: true,
          constraints: [match: ~r/^[a-z][a-z0-9_]*$/]
        attribute :name, :string, public?: true
        attribute :realm, :atom, allow_nil?: false, public?: true

        attribute :permissions, {:array, #{inspect(Module.concat(ctx.access, Permission))}},
          default: [],
          public?: true

        attribute :built_in?, :boolean, default: false, public?: true
      end

      identities do
        identity :unique_key_per_realm, [:key, :realm]#{pre_check(ctx)}
      end

      actions do
        defaults [:read]

        create :create do
          accept [:key, :name, :realm, :permissions]
          validate Hidra.Account.Validations.NoEscalation
        end

        # Papéis do sistema (`built_in?`): só o seed, com o ator de sistema (action `internal`).
        create :seed do
          accept [:key, :name, :realm, :permissions, :built_in?]
        end

        update :update do
          accept [:name, :permissions]#{non_atomic(ctx)}
          validate Hidra.Account.Validations.NoEscalation
        end

        destroy :destroy do
          primary? true
          require_atomic? false
          validate {Hidra.Account.Validations.RoleNotInUse, users: #{inspect(ctx.user)}}
        end
      end

      permissions do
        realm :backoffice
        # Ver os papéis basta `users_read`: a tela de contas mostra e atribui papéis.
        action :read, :users_read
        action [:read, :create, :update, :destroy], :roles_manage
        internal [:seed]
      end
      """
    end

    defp seeds_module(ctx, password?) do
      role = inspect(Module.concat(ctx.access, Role))
      realms = Enum.map_join(ctx.realms, ", ", &inspect/1)
      dev_owner = if password? and :backoffice in ctx.realms, do: dev_owner_fun(ctx), else: ""

      """
      @moduledoc \"\"\"
      Papéis do sistema (`built_in?`). Idempotente: cria só o que falta. Roda com o ator de sistema
      (ADR-0016 do Hidra: seed de papéis fora de uma action, com o ator de sistema).

          #{inspect(ctx.access)}.Seeds.run()

      Com o módulo tenant, os papéis dos realms de tenant (`config :hidra, tenant_realms:`) são de
      cada tenant: `run/0` cria só os da plataforma, e `run_tenant/1` os de um tenant (chamado na
      criação do tenant).
      \"\"\"

      require Ash.Query

      @realms [#{realms}]

      @doc "Cria os papéis do sistema da plataforma (realms sem tenant) que ainda não existem."
      def run, do: seed(Enum.reject(roles(), &(&1.realm in tenant_realms())), nil)

      @doc "Cria os papéis do sistema de um tenant (realms de tenant) que ainda não existem."
      def run_tenant(tenant), do: seed(Enum.filter(roles(), &(&1.realm in tenant_realms())), tenant)

      defp roles do
        [%{key: :owner, realm: :backoffice, name: "Dono", permissions: [:internal_owner]}] ++
          Enum.map(@realms, &%{key: :member, realm: &1, name: "Membro", permissions: []})
      end

      defp tenant_realms, do: Application.get_env(:hidra, :tenant_realms, [])

      defp seed(roles, tenant) do
        actor = Hidra.Access.system_actor()

        for attrs <- roles, attrs.realm in @realms, not exists?(attrs, tenant, actor) do
          #{role}
          |> Ash.Changeset.for_create(:seed, Map.put(attrs, :built_in?, true),
            actor: actor,
            tenant: tenant
          )
          |> Ash.create!()
        end

        :ok
      end

      defp exists?(%{key: key, realm: realm}, tenant, actor) do
        #{role}
        |> Ash.Query.filter(key == ^key and realm == ^realm)
        |> Ash.Query.set_tenant(tenant)
        |> Ash.exists?(actor: actor)
      end
      #{dev_owner}
      """
    end

    defp dev_owner_fun(ctx) do
      role = inspect(Module.concat(ctx.access, Role))
      user = inspect(ctx.user)

      """

      @doc \"\"\"
      Conta de dono do backoffice para desenvolvimento, chamada pelo `priv/repo/seeds.exs` só em dev.
      Idempotente: email que já existe fica como está. Entra por `Ash.Seed`, como nos testes, com a
      senha passada pelo hash da estratégia de senha.
      \"\"\"
      def dev_owner(email, password) do
        actor = Hidra.Access.system_actor()

        #{user}
        |> Ash.Query.filter(email == ^email)
        |> Ash.read_one!(actor: actor) || create_dev_owner(email, password, actor)
      end

      defp create_dev_owner(email, password, actor) do
        owner =
          #{role}
          |> Ash.Query.filter(key == :owner and realm == :backoffice)
          |> Ash.read_one!(actor: actor) ||
            raise "sem o papel :owner do backoffice; rode #{inspect(Module.concat(ctx.access, Seeds))}.run() antes"

        {:ok, hashed} =
          AshAuthentication.Info.strategy!(#{user}, :password).hash_provider.hash(password)

        Ash.Seed.seed!(#{user}, %{
          email: email,
          realm: :backoffice,
          role_id: owner.id,
          hashed_password: hashed
        })
      end
      """
    end

    defp append_once(content, block),
      do: if(content =~ "dev_owner(", do: content, else: content <> block)

    # `priv/repo/seeds.exs` (que o `mix setup` e o `hidra.new` rodam; o `ash.setup` não) ganha a conta de dono de dev, com uma
    # senha aleatória deste projeto: entra-se no admin e no front logo depois do setup.
    defp dev_owner_seed(igniter, ctx, password?) do
      seeds = Module.concat(ctx.access, Seeds)
      path = "priv/repo/seeds.exs"

      cond do
        not password? or :backoffice not in ctx.realms ->
          igniter

        not (module_source(igniter, seeds) =~ "def dev_owner") ->
          igniter

        true ->
          password = 18 |> :crypto.strong_rand_bytes() |> Base.url_encode64(padding: false)

          block = """

          # Conta de dono do backoffice para desenvolvimento (hidra.rbac.install), com uma senha só
          # deste projeto. Roda só em dev (`mix setup` ou `mix run priv/repo/seeds.exs`).
          if Mix.env() == :dev do
            :ok = #{inspect(seeds)}.run()
            #{inspect(seeds)}.dev_owner("dono@exemplo.test", "#{password}")
          end
          """

          Igniter.create_or_update_file(igniter, path, String.trim_leading(block), fn source ->
            Rewrite.Source.update(source, :content, &append_once(&1, block))
          end)
      end
    end

    # Code interface que as telas do admin (papéis e contas) chamam.
    defp add_role_interfaces(igniter, ctx) do
      role = Module.concat(ctx.access, Role)

      [
        {ctx.access, role, :list_roles, "define :list_roles, action: :read"},
        {ctx.access, role, :get_role, "define :get_role, action: :read, get_by: [:id]"},
        {ctx.access, role, :create_role, "define :create_role, action: :create"},
        {ctx.access, role, :update_role, "define :update_role, action: :update"},
        {ctx.access, role, :destroy_role, "define :destroy_role, action: :destroy"},
        {ctx.accounts, ctx.user, :assign_user_role,
         "define :assign_user_role, action: :assign_role, args: [:role_id]"}
      ]
      |> add_defines(igniter)
    end

    # O papel entra no bloco `account` só com o módulo rbac.
    defp add_role_to_account(igniter, ctx) do
      if module_source(igniter, ctx.user) =~ "role_resource" do
        igniter
      else
        ResourceIgniter.add_block(igniter, ctx.user, :account, """
        role_resource #{inspect(Module.concat(ctx.access, Role))}
        default_role :member
        """)
      end
    end

    defp add_permissions_block(igniter, ctx) do
      actions = user_actions(igniter, ctx.user)
      {own, actions} = Enum.split_with(actions, &(&1 in @own_actions))
      {internal, rest} = Enum.split_with(actions, &(&1 in @login_actions))
      {reads, writes} = Enum.split_with(rest, &(&1 == :read))

      lines =
        ["realm :backoffice"] ++
          Enum.map(reads, &"action #{inspect(&1)}, :users_read") ++
          if(writes == [], do: [], else: ["action #{inspect(writes)}, :users_manage"]) ++
          if(internal == [], do: [], else: ["internal #{inspect(internal)}"]) ++
          if(own == [], do: [], else: ["own #{inspect(own)}"])

      add_block_once(igniter, ctx.user, :permissions, Enum.join(lines, "\n"))
    end

    # Lê as actions do `User` gerado (as do AshAuthentication e as que o projeto já tinha) e
    # soma `assign_role`, que o `Hidra.Dsl.Account` acrescenta na compilação.
    defp user_actions(igniter, user) do
      source = module_source(igniter, user)

      named =
        ~r/^\s*(?:create|read|update|destroy|action)\s+:(\w+)/m
        |> Regex.scan(source, capture: :all_but_first)
        |> List.flatten()
        |> Enum.map(&String.to_atom/1)

      defaults =
        case Regex.run(~r/defaults\(?\s*\[([^\]]*)\]/, source, capture: :all_but_first) do
          [list] ->
            ~r/:(\w+)/
            |> Regex.scan(list, capture: :all_but_first)
            |> List.flatten()
            |> Enum.map(&String.to_atom/1)

          _ ->
            []
        end

      Enum.uniq(defaults ++ named ++ generated_by_auth(source) ++ [:assign_role])
    end

    # Actions que o AshAuthentication cria na compilação a partir de add-ons e estratégias, e que
    # por isso não aparecem como `create :x` no fonte. Entram como `internal`.
    defp generated_by_auth(source) do
      confirm =
        case Regex.run(~r/confirm_action_name\(?\s*:(\w+)/, source, capture: :all_but_first) do
          [name] -> [String.to_atom(name)]
          nil -> if source =~ ~r/confirmation[\s(]+:\w+/, do: [:confirm], else: []
        end

      log_out = if source =~ ~r/log_out_everywhere\s+do/, do: [:log_out_everywhere], else: []

      remember =
        ~r/remember_me[\s(]+:(\w+)/
        |> Regex.scan(source, capture: :all_but_first)
        |> List.flatten()
        |> Enum.map(&:"sign_in_with_#{&1}")

      confirm ++ log_out ++ remember
    end

    # Testes de acesso que a spec 02 promete (cobertura, escalada, revogação, papel em uso), no
    # projeto, para o agente partir de testes que já passam. Contas entram por `Ash.Seed`, sem
    # action e sem `authorize?: false` (guia Test Resources).
    defp create_access_test(igniter, ctx, password?) do
      path = "test/#{ctx.app}/access_test.exs"
      data_case = Module.concat(ProjectModule.module_name_prefix(igniter), DataCase)
      {data_case?, igniter} = ProjectModule.module_exists(igniter, data_case)

      Igniter.create_new_file(igniter, path, access_test(ctx, data_case, data_case?, password?),
        on_exists: :skip
      )
    end

    defp access_test(ctx, data_case, data_case?, password?) do
      role = inspect(Module.concat(ctx.access, Role))
      seeds = inspect(Module.concat(ctx.access, Seeds))
      user = inspect(ctx.user)

      use_case =
        if data_case?,
          do: "use #{inspect(data_case)}, async: true",
          else: "use ExUnit.Case, async: false"

      password = if password?, do: ", hashed_password: \"seed\"", else: ""

      dev_owner_test =
        if password? and :backoffice in ctx.realms,
          do: """

            test "dev_owner: cria o dono do backoffice uma vez, com login por senha" do
              user = Seeds.dev_owner("dev@exemplo.test", "senha-de-dev-123")

              assert user.realm == :backoffice
              assert user.role_id == role(:owner).id
              assert Seeds.dev_owner("dev@exemplo.test", "outra-senha-456").id == user.id
            end
          """,
          else: ""

      """
      defmodule #{inspect(ctx.access)}Test do
        @moduledoc false
        #{use_case}

        require Ash.Query

        alias Hidra.Access
        alias #{seeds}

        @system Access.system_actor()

        setup do
          :ok = Seeds.run()
          :ok
        end

        defp role!(attrs) do
          #{role}
          |> Ash.Changeset.for_create(:create, Map.put_new(attrs, :realm, :backoffice), actor: @system)
          |> Ash.create!()
        end

        defp role(key) do
          #{role}
          |> Ash.Query.filter(key == ^key and realm == :backoffice)
          |> Ash.read_one!(actor: @system)
        end

        defp user!(email, role) do
          Ash.Seed.seed!(#{user}, %{email: email, realm: :backoffice, role_id: role.id#{password}})
        end

        defp actor(permissions), do: %{id: Ash.UUID.generate(), role: %{permissions: permissions}}

        #{dev_owner_test}
        test "cobertura: toda permissão do catálogo é usada por alguma action" do
          {:ok, manifest} = Hidra.Manifest.generate(#{inspect(ctx.app)})
          assert Hidra.Manifest.problems(manifest).unused_permissions == []
        end

        test "escalada: quem atribui não concede papel com permissão que não tem" do
          user = user!("escalada@exemplo.com", role(:member))

          assert {:error, _} =
                   user
                   |> Ash.Changeset.for_update(:assign_role, %{role_id: role(:owner).id},
                     actor: actor([:users_manage])
                   )
                   |> Ash.update()
        end

        test "escalada: permissão reservada não vai para papel editável" do
          assert {:error, _} =
                   #{role}
                   |> Ash.Changeset.for_create(
                     :create,
                     %{key: :fake_owner, realm: :backoffice, permissions: [:internal_owner]},
                     actor: @system
                   )
                   |> Ash.create()
        end

        test "revogação: tirar a permissão do papel vale no próximo load_role" do
          editor = role!(%{key: :editor, permissions: [:users_read]})
          user = user!("revogacao@exemplo.com", editor)

          {:ok, loaded} = Access.load_role(user)
          assert Access.can?(loaded, :users_read)

          editor
          |> Ash.Changeset.for_update(:update, %{permissions: []}, actor: @system)
          |> Ash.update!()

          {:ok, reloaded} = Access.load_role(user)
          refute Access.can?(reloaded, :users_read)
        end

        test "papel em uso não pode ser excluído; sem contas, pode" do
          in_use = role!(%{key: :in_use, permissions: []})
          user!("emuso@exemplo.com", in_use)
          assert {:error, _} = Ash.destroy(in_use, actor: @system)

          spare = role!(%{key: :spare, permissions: []})
          assert :ok = Ash.destroy(spare, actor: @system)
        end
      end
      """
    end

    defp wire_router(igniter, ctx) do
      plug = "plug Hidra.Access.Plug, scope: #{inspect(ctx.scope)}"

      case Phoenix.list_routers(igniter) do
        {igniter, []} ->
          igniter

        {igniter, [router]} ->
          igniter
          |> wire_pipelines(router, plug)
          |> Igniter.add_notice("""
          Hidra: no LiveView, acrescente às live sessions protegidas:
            on_mount: [{Hidra.Access.LiveAuth, {:load_role, #{inspect(ctx.scope)}}},
                       {Hidra.Access.LiveAuth, {:require_permission, :users_read}}]
          """)

        {igniter, routers} ->
          Igniter.add_notice(
            igniter,
            "Hidra: há #{length(routers)} routers; acrescente `#{plug}` às pipelines :browser e " <>
              ":api de cada um, depois do plug que carrega o current_user."
          )
      end
    end

    defp wire_pipelines(igniter, router, plug) do
      if String.contains?(module_source(igniter, router), "Hidra.Access.Plug") do
        igniter
      else
        Enum.reduce([:browser, :api], igniter, &wire_pipeline(&2, router, &1, plug))
      end
    end

    defp wire_pipeline(igniter, router, pipeline, plug) do
      case Phoenix.has_pipeline(igniter, router, pipeline) do
        {igniter, true} -> Phoenix.append_to_pipeline(igniter, pipeline, plug, router: router)
        {igniter, false} -> igniter
      end
    end
  end
end
