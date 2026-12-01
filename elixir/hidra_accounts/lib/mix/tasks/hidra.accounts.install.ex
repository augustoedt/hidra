if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Accounts.Install do
    @shortdoc "Instala o módulo accounts: autenticação, User, realms e perfis"

    @moduledoc """
    Instala o módulo `accounts` do Hidra (ADR 0021):

        mix hidra.accounts.install --realms backoffice,product --auth password,google --yes

    Gera as contas pelo AshAuthentication, o `User` com `Hidra.Dsl.Account` (realm, status e um
    perfil por realm), os perfis, o `Scope` e a code interface das contas. Sem o rbac, os perfis
    usam policies Ash (o dono lê e edita o próprio); com `--rbac` (o `hidra.install --with rbac`
    passa), usam o bloco `permissions`. Normalmente chamado pelo `mix hidra.install --with accounts`.

    Opções: `--realms` (padrão `backoffice,product`; `product` é o do auto-cadastro), `--auth`
    (padrão `password`; aceita `google`; `apple` é recusado, ADR 0017).
    """

    use Igniter.Mix.Task

    import Hidra.Gen.Install

    alias Igniter.Libs.Phoenix
    alias Igniter.Project.{Config, Deps}
    alias Igniter.Project.Module, as: ProjectModule

    @supported_auth ~w(password google)

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [realms: :csv, auth: :csv, rbac: :boolean, yes: :boolean],
        aliases: [y: :yes],
        composes: ["ash_authentication.install", "ash.extend"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      realms =
        igniter |> option(:realms, ["backoffice", "product"]) |> Enum.map(&String.to_atom/1)

      auth = option(igniter, :auth, ["password"])

      case Enum.reject(auth, &(&1 in @supported_auth)) do
        [] ->
          ctx = igniter |> context(realms) |> Map.put(:rbac?, igniter.args.options[:rbac] == true)

          igniter
          |> Config.configure_new("config.exs", :hidra, [:realms], ctx.realms)
          |> create_scope(ctx)
          |> install_accounts(ctx, auth)
          |> add_account_interfaces(ctx)
          |> unverified_sender_links(ctx)
          |> configure_modules([:accounts])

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

    # O Igniter entrega `[]` para opção `:csv` ausente.
    defp option(igniter, key, default) do
      case igniter.args.options[key] do
        value when value in [nil, []] -> default
        value -> value
      end
    end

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
      |> create_profiles_test(ctx)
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

    # Teste de acesso dos perfis (struct/resource-has-access-test): o dono lê o próprio perfil e
    # outra conta não. Só com seed, para valer com ou sem rbac e tenant.
    defp create_profiles_test(igniter, ctx) do
      app = Igniter.Project.Application.app_name(igniter)
      {use_case, igniter} = Hidra.Gen.Igniter.use_case(igniter)

      tests =
        Enum.map_join(ctx.realms, "\n", fn realm ->
          profile = inspect(profile_module(ctx, realm))

          """
            test "perfil do realm #{realm}: o dono lê o próprio, outra conta não" do
              owner = account(#{inspect(realm)})
              other = account(#{inspect(realm)})
              Ash.Seed.seed!(#{profile}, %{user_id: owner.id})

              assert {:ok, [_]} = Ash.read(#{profile}, actor: owner)
              assert {:ok, []} = Ash.read(#{profile}, actor: other)
            end
          """
        end)

      Igniter.create_new_file(
        igniter,
        "test/#{app}/accounts/profiles_test.exs",
        """
        defmodule #{inspect(ctx.accounts)}.ProfilesTest do
          @moduledoc false
          #{use_case}

          alias #{inspect(ctx.user)}

          # Conta criada direto (seed); com senha, o campo `hashed_password` é obrigatório.
          defp account(realm) do
            attrs = %{email: "conta\#{System.unique_integer([:positive])}@x.com", realm: realm}

            attrs =
              if Ash.Resource.Info.attribute(User, :hashed_password),
                do: Map.put(attrs, :hashed_password, "x"),
                else: attrs

            Ash.Seed.seed!(User, attrs)
          end

        #{tests}end
        """,
        on_exists: :skip
      )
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

    defp add_account_interfaces(igniter, ctx) do
      [
        {ctx.accounts, ctx.user, :list_users, "define :list_users, action: :read"},
        {ctx.accounts, ctx.user, :get_user, "define :get_user, action: :read, get_by: [:id]"}
      ]
      |> add_defines(igniter)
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
  end
end
