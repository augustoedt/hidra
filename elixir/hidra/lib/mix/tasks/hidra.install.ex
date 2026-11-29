if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Install do
    @shortdoc "Instala as contas e o RBAC do Hidra num projeto Phoenix/Ash"

    @moduledoc """
    Instala as contas e o RBAC do Hidra (fase 3 do roadmap): papéis, permissões, usuário único com
    perfil por realm e autenticação.

        mix hidra.install --realms backoffice,product --auth password,google --yes
        mix hidra.install --dry-run                  # mostra o diff sem gravar

    ## Opções

      * `--realms` — tipos de conta (padrão `backoffice,product`). Cada um ganha um perfil
        (`<Realm>Profile`) e um papel padrão (`member`). O realm `product` é o do auto-cadastro.
      * `--auth` — estratégias (padrão `password`). Aceita `password` e `google`. `apple` é
        recusado até o AshAuthentication aceitar o `assent` corrigido (ADR 0017).
      * `--yes` e `--dry-run` — do Igniter.

    ## O que gera

      * `config`: `:hidra` (catálogo e realms), `base_resources: [Hidra.Resource]` e as configs do
        Ash que o RBAC exige (leitura negada vira lista vazia).
      * Domain `<App>.Access` com `Hidra.Domain`: `Permission` (catálogo), `Role` (papéis no banco,
        com `NoEscalation`) e `Seeds` (papéis built-in, idempotente).
      * `<App>.Scope` (`Ash.Scope.ToOpts`, ADR 0014).
      * Contas pelo instalador do AshAuthentication; no `User`, `Hidra.Dsl.Account` e
        `Hidra.Dsl.Permissions` com as actions de login como `internal`, e um perfil por realm.

    Rodar de novo não duplica nada: cada passo confere se o módulo, a config ou o bloco já existe.
    Documentação seguida: `igniter/usage-rules.md`, os instaladores `ash_authentication.install` e
    `ash_authentication.add_strategy`, e `docs/spec/02-rbac.md` do Hidra.
    """

    use Igniter.Mix.Task

    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Config, Deps, Formatter}
    alias Igniter.Project.Module, as: ProjectModule

    @supported_auth ~w(password google)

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
        schema: [realms: :csv, auth: :csv, with: :csv, yes: :boolean],
        composes: [
          "ash_authentication.install",
          "ash.gen.domain",
          "ash.extend",
          "hidra.admin.install",
          "hidra.boundary.install"
        ],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      # Os padrões ficam aqui: o Igniter entrega `[]` para opção `:csv` ausente.
      realms =
        igniter |> option(:realms, ["backoffice", "product"]) |> Enum.map(&String.to_atom/1)

      auth = option(igniter, :auth, ["password"])

      with {:ok, modules, explicit?} <- modules(igniter),
           [] <- Enum.reject(auth, &(&1 in @supported_auth)) do
        install(igniter, realms, auth, modules, explicit?)
      else
        {:error, message} ->
          Igniter.add_issue(igniter, message)

        ["apple" | _] ->
          Igniter.add_issue(
            igniter,
            "--auth apple é recusado: o AshAuthentication 4.15.1 prende o assent na 0.2.13, com o " <>
              "CVE crítico EEF-CVE-2026-117656 no login com Apple. Use password ou google (ADR 0017)."
          )

        other ->
          Igniter.add_issue(
            igniter,
            "--auth não suporta #{Enum.join(other, ", ")}. Use #{Enum.join(@supported_auth, ", ")}."
          )
      end
    end

    # `--with accounts,rbac,admin` (ADR 0021). Sem a opção: contas e RBAC, mais admin, api e
    # audit quando o projeto já tem o que eles precisam (o comportamento de antes da opção).
    defp modules(igniter) do
      case option(igniter, :with, nil) do
        nil ->
          {:ok, declared_modules(igniter) || default_modules(igniter), false}

        names ->
          case names |> Enum.map(&String.to_atom/1) |> Hidra.Modules.resolve() do
            {:ok, modules} ->
              {:ok, modules, true}

            {:error, unknown} ->
              {:error,
               "--with não conhece #{Enum.map_join(unknown, ", ", &to_string/1)}. Módulos: " <>
                 Enum.map_join(Hidra.Modules.names() -- [:core], ", ", &to_string/1) <> "."}
          end
      end
    end

    # Projeto que já declara `config :hidra, modules` reinstala o que declarou: rodar de novo sem
    # `--with` não acrescenta módulo por ter achado uma dependência nova.
    defp declared_modules(igniter) do
      igniter = Igniter.include_existing_file(igniter, "config/config.exs")

      with {:ok, source} <- Rewrite.source(igniter.rewrite, "config/config.exs"),
           [_, list] <-
             Regex.run(
               ~r/config\(?\s*:hidra,[^\n]*(?:\n\s+[^\n]*)*?modules:\s*\[([^\]]*)\]/,
               Rewrite.Source.get(source, :content)
             ),
           names =
             Regex.scan(~r/:(\w+)/, list) |> Enum.map(fn [_, name] -> String.to_atom(name) end),
           {:ok, modules} <- Hidra.Modules.resolve(names) do
        modules
      else
        _ -> nil
      end
    end

    defp default_modules(igniter) do
      {admin?, _igniter} =
        ProjectModule.module_exists(igniter, Phoenix.web_module_name(igniter, "LiveUserAuth"))

      [:core, :accounts, :rbac] ++
        if(admin?, do: [:admin], else: []) ++
        if(Deps.has_dep?(igniter, :ash_json_api), do: [:api], else: []) ++
        if(Deps.has_dep?(igniter, :ash_paper_trail), do: [:audit], else: [])
    end

    defp option(igniter, key, default) do
      case igniter.args.options[key] do
        value when value in [nil, []] -> default
        value -> value
      end
    end

    defp install(igniter, realms, auth, modules, explicit?) do
      app = Igniter.Project.Application.app_name(igniter)
      ctx = igniter |> context(app, realms) |> Map.put(:rbac?, :rbac in modules)

      igniter
      |> configure_core()
      |> then(&if(:accounts in modules, do: accounts(&1, ctx, auth), else: &1))
      |> then(&if(:rbac in modules, do: rbac(&1, ctx, "password" in auth), else: &1))
      |> then(&if(:admin in modules, do: maybe_admin(&1, explicit?), else: &1))
      |> Igniter.compose_task("hidra.boundary.install", [])
      |> configure_modules(modules)
      |> Igniter.add_notice("""
      Hidra: módulos #{Enum.map_join(modules -- [:core], ", ", &to_string/1)} instalados. Próximos passos:
        1. mix ash.codegen add_hidra_accounts && mix ash.migrate
        2. #{if :rbac in modules, do: "#{inspect(ctx.access)}.Seeds.run() (papéis built-in)", else: "crie as contas pelo fluxo de autenticação"}
        3. mix hidra.check --format json
           O Boundary já foi ligado (hidra.boundary.install): rode `mix deps.get` se o boundary
           acabou de entrar no mix.exs.
      """)
    end

    @doc false
    # Módulo accounts: realms, Scope, contas pelo AshAuthentication, perfis e a code interface
    # das contas. `hidra.accounts.install` chama esta função.
    def accounts(igniter, ctx, auth) do
      igniter
      |> Config.configure_new("config.exs", :hidra, [:realms], ctx.realms)
      |> create_scope(ctx)
      |> install_accounts(ctx, auth)
      |> add_account_interfaces(ctx)
      |> unverified_sender_links(ctx)
    end

    # Sem o AshAuthentication.Phoenix não existem as rotas de confirmação e de nova senha: o link
    # do email vai para a aplicação que recebe o usuário (o front, outra web), com o caminho do
    # sender. Sem isso, `~p` não acha a rota e a compilação estrita falha.
    defp unverified_sender_links(igniter, ctx) do
      if Deps.has_dep?(igniter, :ash_authentication_phoenix) do
        igniter
      else
        prefix = inspect(ctx.user) <> ".Senders."
        web = Phoenix.web_module(igniter)

        {igniter, senders} =
          ProjectModule.find_all_matching_modules(igniter, fn module, _zipper ->
            String.starts_with?(inspect(module), prefix)
          end)

        Enum.reduce(senders, igniter, fn sender, igniter ->
          Igniter.update_file(
            igniter,
            ProjectModule.proper_location(igniter, sender),
            &rewrite_links(&1, web)
          )
        end)
      end
    end

    defp rewrite_links(source, web),
      do:
        Rewrite.Source.update(
          source,
          :content,
          plain_links(Rewrite.Source.get(source, :content), web)
        )

    @doc false
    def plain_links(content, web) do
      if content =~ "~p\"" do
        content
        |> String.replace(~r/^\s*use [\w.]+, :verified_routes\n/m, "")
        |> String.replace(
          "  use AshAuthentication.Sender\n",
          "  use AshAuthentication.Sender\n\n  # Links do email: caminho na aplicação que recebe o usuário (o front ou outra web).\n",
          global: false
        )
        |> String.replace(~r/url\(~p"([^"]*)"\)/, "\"\#{#{inspect(web)}.Endpoint.url()}\\1\"")
      else
        content
      end
    end

    @doc false
    # Módulo rbac: catálogo, papéis, permissões no User, plug e testes de acesso.
    # `hidra.rbac.install` chama esta função.
    def rbac(igniter, ctx, password?) do
      igniter
      |> configure_rbac(ctx)
      |> install_access(ctx)
      |> Igniter.compose_task("ash.extend", [inspect(ctx.user), "Hidra.Dsl.Permissions"])
      |> add_role_to_account(ctx)
      |> add_permissions_block(ctx)
      |> add_role_interfaces(ctx)
      |> wire_router(ctx)
      |> create_access_test(ctx, password?)
    end

    @doc false
    def context_for(igniter, realms, modules) do
      app = Igniter.Project.Application.app_name(igniter)
      igniter |> context(app, realms) |> Map.put(:rbac?, :rbac in modules)
    end

    @doc false
    # Acrescenta os módulos a `config :hidra, :modules`, sem tirar os que já estão.
    def configure_modules(igniter, modules) do
      Enum.reduce(modules -- [:core], igniter, fn module, igniter ->
        Config.configure(igniter, "config.exs", :hidra, [:modules], [module],
          updater: &Igniter.Code.List.append_new_to_list(&1, module)
        )
      end)
    end

    defp context(igniter, app, realms) do
      prefix = ProjectModule.module_name_prefix(igniter)

      %{
        app: app,
        realms: realms,
        access: Module.concat(prefix, Access),
        accounts: Module.concat(prefix, Accounts),
        user: Module.concat([prefix, Accounts, User]),
        scope: Module.concat(prefix, Scope),
        repo: Module.concat(prefix, Repo),
        postgres?: Deps.has_dep?(igniter, :ash_postgres)
      }
    end

    # -- config -----------------------------------------------------------------------------

    # Núcleo: formatter, Credo e as configs do Ash que valem para qualquer projeto.
    defp configure_core(igniter) do
      igniter
      |> Config.configure_new(
        "config.exs",
        :ash,
        [:default_string_length_count],
        :codepoints
      )
      # Senha e token não aparecem em mensagens de erro (guia Backwards Compatibility Config).
      |> Config.configure_new("config.exs", :ash, [:redact_sensitive_values_in_errors?], true)
      |> Formatter.import_dep(:hidra)
      |> credo_config()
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

    defp credo_config(igniter) do
      cond do
        not Igniter.exists?(igniter, ".credo.exs") ->
          Igniter.create_new_file(
            igniter,
            ".credo.exs",
            ~s|%{configs: [%{name: "default", plugins: [{Hidra.Credo, []}]}]}\n|
          )

        module_file_contains?(igniter, ".credo.exs", "Hidra.Credo") ->
          igniter

        true ->
          Igniter.add_notice(
            igniter,
            "Hidra: acrescente {Hidra.Credo, []} aos plugins do .credo.exs."
          )
      end
    end

    defp module_file_contains?(igniter, path, text) do
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> String.contains?(Rewrite.Source.get(source, :content), text)
        _ -> false
      end
    end

    # -- Access: Permission, Role, Seeds ----------------------------------------------------

    defp install_access(igniter, ctx) do
      igniter
      |> unless_exists(
        ctx.access,
        &Igniter.compose_task(&1, "ash.gen.domain", [inspect(ctx.access)])
      )
      |> Igniter.compose_task("ash.extend", [inspect(ctx.access), "Hidra.Domain"])
      |> create_new(Module.concat(ctx.access, Permission), permission_module())
      |> create_resource(Module.concat(ctx.access, Role), role_module(ctx), ctx.access)
      |> create_new(Module.concat(ctx.access, Seeds), seeds_module(ctx))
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

    defp add_account_interfaces(igniter, ctx) do
      [
        {ctx.accounts, ctx.user, :list_users, "define :list_users, action: :read"},
        {ctx.accounts, ctx.user, :get_user, "define :get_user, action: :read, get_by: [:id]"}
      ]
      |> add_defines(igniter)
    end

    defp add_defines(defines, igniter) do
      Enum.reduce(defines, igniter, fn {domain, resource, name, code}, igniter ->
        Hidra.Gen.Igniter.add_define(igniter, domain, resource, name, code)
      end)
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
          accept [:key, :name, :realm, :permissions, :built_in?]
          validate Hidra.Account.Validations.NoEscalation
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
      end
      """
    end

    defp seeds_module(ctx) do
      role = inspect(Module.concat(ctx.access, Role))
      realms = Enum.map_join(ctx.realms, ", ", &inspect/1)

      """
      @moduledoc \"\"\"
      Papéis built-in. Idempotente: cria só o que falta. Roda com o ator de sistema.

          #{inspect(ctx.access)}.Seeds.run()
      \"\"\"

      require Ash.Query

      @realms [#{realms}]

      @doc "Cria os papéis built-in que ainda não existem."
      def run do
        actor = Hidra.Access.system_actor()

        roles =
          [%{key: :owner, realm: :backoffice, name: "Dono", permissions: [:internal_owner]}] ++
            Enum.map(@realms, &%{key: :member, realm: &1, name: "Membro", permissions: []})

        for attrs <- roles, attrs.realm in @realms, not exists?(attrs, actor) do
          #{role}
          |> Ash.Changeset.for_create(:create, Map.put(attrs, :built_in?, true), actor: actor)
          |> Ash.create!()
        end

        :ok
      end

      defp exists?(%{key: key, realm: realm}, actor) do
        #{role}
        |> Ash.Query.filter(key == ^key and realm == ^realm)
        |> Ash.exists?(actor: actor)
      end
      """
    end

    # -- Scope ------------------------------------------------------------------------------

    defp create_scope(igniter, ctx) do
      create_new(igniter, ctx.scope, """
      @moduledoc \"\"\"
      Ator e tenant da requisição num struct só (`Ash.Scope`, ADR 0014). A web chama as code
      interfaces com `scope: current_scope`. Nunca carrega `authorize?: false`.
      \"\"\"
      defstruct [:current_user, :current_tenant]

      defimpl Ash.Scope.ToOpts do
        def get_actor(%{current_user: user}), do: {:ok, user}
        def get_tenant(%{current_tenant: nil}), do: :error
        def get_tenant(%{current_tenant: tenant}), do: {:ok, tenant}
        def get_context(_), do: :error
        def get_tracer(_), do: :error
        def get_authorize?(_), do: :error
      end
      """)
    end

    # -- Accounts: User, perfis ------------------------------------------------------------

    defp install_accounts(igniter, ctx, auth) do
      strategies = Enum.filter(auth, &(&1 == "password"))

      # O instalador do AshAuthentication não é idempotente (repete add-ons): só roda sem User.
      igniter
      |> unless_exists(
        ctx.user,
        &Igniter.compose_task(
          &1,
          "ash_authentication.install",
          ["--accounts", inspect(ctx.accounts), "--user", inspect(ctx.user)] ++
            Enum.flat_map(strategies, fn strategy -> ["--auth-strategy", strategy] end)
        )
      )
      |> Igniter.compose_task("ash.extend", [inspect(ctx.accounts), "Hidra.Domain"])
      |> maybe_google(ctx, "google" in auth, "password" in auth)
      |> create_profiles(ctx)
      |> Igniter.compose_task("ash.extend", [inspect(ctx.user), "Hidra.Dsl.Account"])
      |> add_account_block(ctx)
      |> add_signup_changes(ctx)
    end

    # Google (ADR 0017): estratégia, `UserIdentity` (vínculo por iss/sub), `register_with_google`
    # e os segredos lidos do ambiente. Só o realm `product` nasce pelo Google (mudança global de
    # realm em `add_signup_changes`).
    defp maybe_google(igniter, _ctx, false, _password?), do: igniter

    defp maybe_google(igniter, ctx, true, password?) do
      identity = Module.concat(ctx.accounts, UserIdentity)
      secrets = Module.concat(ProjectModule.module_name_prefix(igniter), Secrets)

      igniter
      |> AshAuthentication.Igniter.ensure_user_identity_resource(ctx.user, identity)
      |> AshAuthentication.Igniter.add_new_strategy(ctx.user, :google, :google, """
      google do
        client_id #{inspect(secrets)}
        client_secret #{inspect(secrets)}
        redirect_uri #{inspect(secrets)}
        identity_resource #{inspect(identity)}
      end
      """)
      |> google_secrets(ctx, secrets)
      |> google_email(ctx, password?)
      |> Ash.Resource.Igniter.add_new_action(ctx.user, :register_with_google, """
      create :register_with_google do
        argument :user_info, :map, allow_nil?: false
        argument :oauth_tokens, :map, allow_nil?: false, sensitive?: true
        upsert? true
        upsert_identity :unique_email
        upsert_fields []

        change AshAuthentication.GenerateTokenChange
        change AshAuthentication.Strategy.OAuth2.IdentityChange

        change fn changeset, _ ->
          user_info = Ash.Changeset.get_argument(changeset, :user_info)
          Ash.Changeset.change_attributes(changeset, Map.take(user_info, ["email"]))
        end
      end
      """)
    end

    defp google_secrets(igniter, ctx, secrets) do
      Enum.reduce(
        [
          client_id: "GOOGLE_CLIENT_ID",
          client_secret: "GOOGLE_CLIENT_SECRET",
          redirect_uri: "GOOGLE_REDIRECT_URI"
        ],
        igniter,
        fn {key, env}, igniter ->
          app_key = :"google_#{key}"

          igniter
          |> AshAuthentication.Igniter.add_new_secret_from_env(
            secrets,
            ctx.user,
            [:authentication, :strategies, :google, key],
            app_key
          )
          |> Config.configure_runtime_env(
            :prod,
            ctx.app,
            [app_key],
            {:code, Sourceror.parse_string!("System.get_env(#{inspect(env)})")}
          )
          |> Config.configure_runtime_env(
            :dev,
            ctx.app,
            [app_key],
            {:code, Sourceror.parse_string!("System.get_env(#{inspect(env)})")}
          )
        end
      )
    end

    # Com senha, o email e a identity `:unique_email` já existem; o `hashed_password` passa a
    # aceitar nulo, para conta só com Google. Sem senha, o email e a identity são criados aqui.
    defp google_email(igniter, ctx, true) do
      path = ProjectModule.proper_location(igniter, ctx.user)

      Igniter.update_file(igniter, path, fn source ->
        Rewrite.Source.update(source, :content, fn content ->
          Regex.replace(
            ~r/(attribute :hashed_password, :string do.*?)allow_nil\?\(?\s*false\)?/s,
            content,
            "\\1allow_nil? true"
          )
        end)
      end)
    end

    defp google_email(igniter, ctx, false) do
      igniter
      |> Ash.Resource.Igniter.add_new_attribute(ctx.user, :email, """
      attribute :email, :ci_string do
        allow_nil? false
        public? true
      end
      """)
      |> add_block_once(
        ctx.user,
        :identities,
        "identity :unique_email, [:email]#{pre_check(ctx)}"
      )
    end

    defp create_profiles(igniter, ctx) do
      Enum.reduce(ctx.realms, igniter, fn realm, igniter ->
        module = profile_module(ctx, realm)

        igniter
        |> create_resource(
          module,
          """
          @moduledoc "Perfil das contas do realm #{realm}: os campos próprios deste tipo de conta."
          #{profile_use(ctx)}
            domain: #{inspect(ctx.accounts)}#{data_layer(ctx, "#{realm}_profiles")}

          attributes do
            uuid_primary_key :id
          end

          relationships do
            belongs_to :user, #{inspect(ctx.user)}, allow_nil?: false, public?: true
          end

          identities do
            identity :unique_user, [:user_id]#{pre_check(ctx)}
          end

          actions do
            defaults [:read, create: []]

            update :update do
              accept []#{non_atomic(ctx)}
            end
          end

          #{profile_access(ctx, realm)}
          """,
          ctx.accounts
        )
      end)
    end

    # Com rbac, o perfil usa o bloco `permissions`; sem ele, policies Ash comuns: o dono lê e
    # edita o próprio perfil, e o ator de sistema (que cria o perfil no cadastro) passa.
    defp profile_use(%{rbac?: true}), do: "use Hidra.Resource,"
    defp profile_use(_ctx), do: "use Ash.Resource,\n  authorizers: [Ash.Policy.Authorizer],"

    defp profile_access(%{rbac?: true}, realm) do
      """
      permissions do
        realm #{inspect(realm)}
        action :read, :users_read
        action [:create, :update], :users_manage
        own [:read, :update], via: :user
      end
      """
    end

    defp profile_access(_ctx, _realm) do
      """
      policies do
        bypass actor_attribute_equals(:system?, true) do
          authorize_if always()
        end

        policy always() do
          authorize_if relates_to_actor_via(:user)
        end
      end
      """
    end

    defp add_account_block(igniter, ctx) do
      profiles =
        Enum.map_join(ctx.realms, "\n", fn realm ->
          "profile #{inspect(realm)}, #{inspect(profile_module(ctx, realm))}"
        end)

      add_block_once(igniter, ctx.user, :account, profiles)
    end

    # O papel entra no bloco `account` só com o módulo rbac.
    defp add_role_to_account(igniter, ctx) do
      if module_source(igniter, ctx.user) =~ "role_resource" do
        igniter
      else
        Ash.Resource.Igniter.add_block(igniter, ctx.user, :account, """
        role_resource #{inspect(Module.concat(ctx.access, Role))}
        default_role :member
        """)
      end
    end

    # O auto-cadastro (senha e Google) cria a conta no realm `product`, com o perfil vazio do realm
    # (ADR 0017). Global, para não editar as actions geradas pelo AshAuthentication.
    defp add_signup_changes(igniter, ctx) do
      if :product in ctx.realms do
        add_block_once(igniter, ctx.user, :changes, """
        change set_attribute(:realm, :product),
          on: [:create],
          where: [action_is([:register_with_password, :register_with_google])]

        change {Hidra.Account.Changes.ManageProfile, always?: true}, on: [:create]
        """)
      else
        igniter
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

    # -- testes do projeto --------------------------------------------------------------------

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

    # -- web --------------------------------------------------------------------------------

    # Liga o `Hidra.Access.Plug` nas pipelines `:browser` e `:api` do router, sem prompt: com mais
    # de um router, só avisa o que ligar (spec 06: nada interativo).
    # O admin LiveView entra quando o projeto tem Phoenix e o login do AshAuthentication.Phoenix.
    # Pedido com `--with admin`, a falta do AshAuthentication.Phoenix é erro; sem `--with`, aviso.
    defp maybe_admin(igniter, explicit?) do
      live_user_auth = Phoenix.web_module_name(igniter, "LiveUserAuth")

      message =
        "o admin LiveView precisa de #{inspect(live_user_auth)}. Rode " <>
          "`mix igniter.install ash_authentication_phoenix` e depois `mix hidra.admin.install --yes`."

      case ProjectModule.module_exists(igniter, live_user_auth) do
        {true, igniter} -> Igniter.compose_task(igniter, "hidra.admin.install", [])
        {false, igniter} when explicit? -> Igniter.add_issue(igniter, "Hidra: " <> message)
        {false, igniter} -> Igniter.add_notice(igniter, "Hidra: " <> message)
      end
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

    # -- utilidades ---------------------------------------------------------------------------

    defp profile_module(ctx, realm),
      do: Module.concat(ctx.accounts, Macro.camelize("#{realm}_profile"))

    defp data_layer(%{postgres?: true, repo: repo}, table) do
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

    defp data_layer(_ctx, _table), do: ",\n    data_layer: Ash.DataLayer.Ets"

    defp pre_check(%{postgres?: true}), do: ""
    defp pre_check(_), do: ", pre_check?: true"

    # Sem Postgres (ETS), a identity usa `pre_check?`, que acrescenta um hook `before_action`, e o
    # update deixa de poder ser atômico.
    defp non_atomic(%{postgres?: true}), do: ""
    defp non_atomic(_), do: "\n      require_atomic? false"

    defp unless_exists(igniter, module, fun) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)
      if exists?, do: igniter, else: fun.(igniter)
    end

    # `add_block` do Ash sempre acrescenta; o Hidra só escreve o bloco se ele ainda não existe.
    # O bloco `changes` é conferido pela change do Hidra, porque o resource pode ter outras.
    defp add_block_once(igniter, module, block, chunk) do
      marker = if block == :changes, do: "Hidra.Account.Changes.ManageProfile", else: nil

      if block_present?(igniter, module, block, marker),
        do: igniter,
        else: Ash.Resource.Igniter.add_block(igniter, module, block, chunk)
    end

    defp block_present?(igniter, module, block, marker) do
      source = module_source(igniter, module)

      if marker,
        do: String.contains?(source, marker),
        else: Regex.match?(~r/^\s*#{block}\s+do\b/m, source)
    end

    defp module_source(igniter, module) do
      path = ProjectModule.proper_location(igniter, module)

      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> Rewrite.Source.get(source, :content)
        _ -> ""
      end
    end

    # Cria o resource e o registra no domain só quando acabou de criar: se já existia, o registro
    # também já existe. (`add_resource_reference` acha o domain pela config carregada; sem ela,
    # recriaria o domain.)
    defp create_resource(igniter, module, contents, domain) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)

      if exists? do
        Igniter.add_notice(igniter, "#{inspect(module)} já existe; mantido.")
      else
        igniter
        |> ProjectModule.create_module(module, contents)
        |> Ash.Domain.Igniter.add_resource_reference(domain, module)
      end
    end

    defp create_new(igniter, module, contents) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)

      if exists?,
        do: Igniter.add_notice(igniter, "#{inspect(module)} já existe; mantido."),
        else: ProjectModule.create_module(igniter, module, contents)
    end
  end
end
