if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Admin.Install do
    @shortdoc "Gera o shell do admin LiveView (sidebar, menu, painel e rotas)"

    @moduledoc """
    Gera o shell do admin em LiveView (`docs/spec/08-admin.md`):

      * `<App>Web.Admin.Components`: shell (sidebar recolhível, drawer no mobile, header com
        breadcrumb e ações, usuário e logout no rodapé), botão, badge, tabela, campo, estado vazio
        e diálogo de confirmação;
      * `<App>Web.Admin.Nav`: menu, com a permissão de cada item;
      * `<App>Web.Admin.DashboardLive` (`/admin`) e `<App>Web.Admin.NoAccessLive`
        (`/admin/sem-acesso`, a saída de quem não tem `admin_access`);
      * `assets/css/admin.css` com os tokens de cor, importado no `app.css`;
      * o scope `/admin` no router, com a live session `:hidra_admin` protegida por
        `admin_access`;
      * a permissão `admin_access` no catálogo e o teste do admin.

        mix hidra.admin.install --yes

    Precisa do `hidra.install` e do `ash_authentication_phoenix` (login e `LiveUserAuth`). O
    `hidra.install` chama esta task quando os dois existem. Idempotente: arquivo existente não é
    sobrescrito.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Hidra.Gen.Template
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.Config
    alias Igniter.Project.Module, as: ProjectModule

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [yes: :boolean],
        aliases: [y: :yes],
        composes: ["hidra.gen.permission"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      web = Phoenix.web_module(igniter)
      app = Gen.prefix(igniter)
      live_user_auth = Module.concat(web, LiveUserAuth)

      with {:ok, router, igniter} <- router(igniter),
           {:ok, igniter} <-
             require_module(
               igniter,
               live_user_auth,
               "mix igniter.install ash_authentication_phoenix"
             ),
           {:ok, igniter} <-
             require_module(igniter, Gen.catalog(igniter), "mix hidra.install --yes") do
        ctx = %{
          web: web,
          app: app,
          scope: Module.concat(app, Scope),
          auth: live_user_auth,
          router: router,
          access: Module.concat(app, Access),
          accounts: Module.concat(app, Accounts)
        }

        igniter
        |> Igniter.compose_task("hidra.gen.permission", ["admin_access", "Acessar o admin"])
        |> web_permission(:admin_access)
        |> create_files(ctx)
        |> import_css()
        |> add_routes(ctx)
        |> create_test(ctx)
        |> access_screens(ctx)
      else
        {:error, igniter, message} -> Igniter.add_issue(igniter, message)
      end
    end

    # `admin_access` protege a rota, não uma action: fica fora da lista de permissões sem uso.
    defp web_permission(igniter, permission) do
      Config.configure(
        igniter,
        "config.exs",
        :hidra,
        [:web_permissions],
        [permission],
        updater: &Igniter.Code.List.append_new_to_list(&1, permission)
      )
    end

    # Telas de papéis e de contas: arquivos, `form_to_*` no domain Access, rotas, menu e teste.
    # Ficam fora do scope inicial para entrarem também num admin gerado antes delas.
    defp access_screens(igniter, ctx) do
      assigns = [
        web: inspect(ctx.web),
        app: inspect(ctx.app),
        access: inspect(ctx.access),
        accounts: inspect(ctx.accounts),
        permission: inspect(Module.concat(ctx.access, Permission))
      ]

      path = &ProjectModule.proper_location(igniter, Module.concat(ctx.web, &1))

      [
        {"role_index_live.ex.eex", path.("Admin.RoleLive.Index")},
        {"role_form_live.ex.eex", path.("Admin.RoleLive.Form")},
        {"account_index_live.ex.eex", path.("Admin.AccountLive.Index")}
      ]
      |> Enum.reduce(igniter, fn {template, file}, igniter ->
        Igniter.create_new_file(
          igniter,
          file,
          Template.render("admin/liveview/" <> template, assigns, :hidra_admin),
          on_exists: :skip
        )
      end)
      |> Gen.add_ash_phoenix(ctx.access)
      |> Gen.add_admin_routes(ctx.router, [
        ~s(live "/roles", RoleLive.Index, :index),
        ~s(live "/roles/new", RoleLive.Form, :new),
        ~s(live "/roles/:id/edit", RoleLive.Form, :edit),
        ~s(live "/accounts", AccountLive.Index, :index)
      ])
      |> Gen.add_nav_item(
        Module.concat(ctx.web, "Admin.Nav"),
        "/admin/roles",
        ~s(%{label: "Perfis de acesso", path: "/admin/roles", permission: :roles_manage, group: "Acesso"})
      )
      |> Gen.add_nav_item(
        Module.concat(ctx.web, "Admin.Nav"),
        "/admin/accounts",
        ~s(%{label: "Contas", path: "/admin/accounts", permission: :users_read, group: "Acesso"})
      )
      |> create_access_screens_test(ctx, assigns)
    end

    defp create_access_screens_test(igniter, ctx, assigns) do
      conn_case = Module.concat(ctx.web, ConnCase)

      case Gen.exists?(igniter, conn_case) do
        {true, igniter} ->
          Igniter.create_new_file(
            igniter,
            ProjectModule.proper_location(
              igniter,
              Module.concat(ctx.web, "Admin.AccessScreensTest"),
              :test
            ),
            Template.render(
              "admin/liveview/access_screens_test.exs.eex",
              [conn_case: inspect(conn_case)] ++ assigns,
              :hidra_admin
            ),
            on_exists: :skip
          )

        {false, igniter} ->
          igniter
      end
    end

    defp router(igniter) do
      case Phoenix.list_routers(igniter) do
        {igniter, [router]} ->
          {:ok, router, igniter}

        {igniter, []} ->
          {:error, igniter, "Nenhum router Phoenix no projeto: o admin LiveView precisa de um."}

        {igniter, routers} ->
          {:error, igniter,
           "Há #{length(routers)} routers; o admin ainda só é gerado para projeto com um."}
      end
    end

    defp require_module(igniter, module, fix) do
      case Gen.exists?(igniter, module) do
        {true, igniter} ->
          {:ok, igniter}

        {false, igniter} ->
          {:error, igniter, "#{inspect(module)} não existe. Rode `#{fix}` antes do admin."}
      end
    end

    # Módulos vão para o caminho que o Igniter dá ao nome (ele moveria de qualquer jeito, e o
    # `on_exists: :skip` precisa achar o arquivo no mesmo lugar na segunda rodada).
    defp create_files(igniter, ctx) do
      assigns = [web: inspect(ctx.web)]
      path = &ProjectModule.proper_location(igniter, Module.concat(ctx.web, &1))

      [
        {"components.ex.eex", path.("Admin.Components")},
        {"nav.ex.eex", path.("Admin.Nav")},
        {"dashboard_live.ex.eex", path.("Admin.DashboardLive")},
        {"no_access_live.ex.eex", path.("Admin.NoAccessLive")},
        {"realms.ex.eex", path.("Admin.Realms")},
        {"admin.css.eex", "assets/css/admin.css"}
      ]
      |> Enum.reduce(igniter, fn {template, path}, igniter ->
        content = Template.render("admin/liveview/" <> template, assigns, :hidra_admin)
        Igniter.create_new_file(igniter, path, content, on_exists: :skip)
      end)
    end

    # O @import precisa vir logo depois do import do Tailwind (CSS exige imports no começo).
    defp import_css(igniter) do
      path = "assets/css/app.css"

      if Igniter.exists?(igniter, path) do
        Igniter.update_file(igniter, path, fn source ->
          Rewrite.Source.update(
            source,
            :content,
            with_admin_import(Rewrite.Source.get(source, :content))
          )
        end)
      else
        Igniter.add_notice(
          igniter,
          "Hidra: importe assets/css/admin.css no CSS do projeto (tokens do admin)."
        )
      end
    end

    @admin_import ~s(@import "./admin.css";)
    @tailwind_import ~r/^(@import "tailwindcss".*;)$/m

    defp with_admin_import(content) do
      cond do
        content =~ "admin.css" ->
          content

        content =~ @tailwind_import ->
          Regex.replace(@tailwind_import, content, "\\1\n" <> @admin_import, global: false)

        true ->
          @admin_import <> "\n" <> content
      end
    end

    defp add_routes(igniter, ctx) do
      if Gen.source(igniter, ctx.router) =~ ":hidra_admin" do
        igniter
      else
        Phoenix.add_scope(
          igniter,
          "/admin",
          """
          pipe_through :browser

          ash_authentication_live_session :hidra_admin,
            on_mount: [
              {#{inspect(ctx.auth)}, :live_user_required},
              {Hidra.Access.LiveAuth, {:load_role, #{inspect(ctx.scope)}}},
              {Hidra.Access.LiveAuth, {:require_permission, :admin_access, "/admin/sem-acesso"}}
            ] do
            live "/", DashboardLive
          end

          ash_authentication_live_session :hidra_admin_denied,
            on_mount: [
              {#{inspect(ctx.auth)}, :live_user_required},
              {Hidra.Access.LiveAuth, {:load_role, #{inspect(ctx.scope)}}}
            ] do
            live "/sem-acesso", NoAccessLive
          end
          """,
          router: ctx.router,
          arg2: Module.concat(ctx.web, Admin),
          placement: :after
        )
      end
    end

    defp create_test(igniter, ctx) do
      conn_case = Module.concat(ctx.web, ConnCase)
      {conn_case?, igniter} = Gen.exists?(igniter, conn_case)

      if conn_case? do
        Igniter.create_new_file(
          igniter,
          ProjectModule.proper_location(
            igniter,
            Module.concat(ctx.web, "Admin.DashboardLiveTest"),
            :test
          ),
          Template.render(
            "admin/liveview/dashboard_live_test.exs.eex",
            [web: inspect(ctx.web), app: inspect(ctx.app), conn_case: inspect(conn_case)],
            :hidra_admin
          ),
          on_exists: :skip
        )
      else
        Igniter.add_notice(
          igniter,
          "Hidra: sem #{inspect(conn_case)}, o teste do admin não foi gerado."
        )
      end
    end
  end
end
