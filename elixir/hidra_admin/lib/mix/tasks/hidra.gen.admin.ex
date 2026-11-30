if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Admin do
    @shortdoc "Gera as telas do admin LiveView de um resource"

    @moduledoc """
    Gera as telas do admin LiveView de um resource (`docs/spec/08-admin.md`).

        mix hidra.gen.admin Invitations.Invitation --pages index,show,form,destroy --nav "Convites" --yes

    `--pages` (padrão `index,show,form,destroy`): `index` lista paginada com ações por linha;
    `show` detalhe; `form` criar e editar com `AshPhoenix.Form`; `destroy` exclusão com
    confirmação na lista. `--nav` é o rótulo do menu (padrão: o nome do resource). `--labels`
    dá o rótulo de cada campo na tela e no histórico (`note:Nota,email:E-mail`; padrão: o nome do
    atributo capitalizado).

    Lê o resource compilado: a code interface do domain (`list_<plural>`, `get_<singular>`,
    `create_`, `update_` e `destroy_<singular>`, como o `hidra.gen.resource` gera), a read
    primária paginada, os atributos públicos e as permissões do bloco `permissions`. As páginas
    chamam só a code interface, mostram cada botão pelo `can_<define>?(current_scope, ...)` e
    protegem a rota pela permissão de leitura. Gera também as rotas na live session
    `:hidra_admin`, o item do menu e o teste. Idempotente: página existente não é sobrescrita.

    Precisa do shell (`mix hidra.admin.install`) e do projeto compilado: um resource criado no
    mesmo `hidra.plan` ainda não está carregado.
    """

    use Igniter.Mix.Task

    alias Hidra.Dsl.Permissions.Info, as: Permissions
    alias Hidra.Gen.Igniter, as: Gen
    alias Hidra.Gen.Template
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.Module, as: ProjectModule
    alias Mix.Tasks.Hidra.Gen.Domain

    @pages ~w(index show form destroy)
    @skip_columns [:inserted_at, :updated_at]

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:resource],
        schema: [pages: :string, nav: :string, labels: :string, yes: :boolean],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      resource = resource(igniter, igniter.args.positional.resource)
      web = Phoenix.web_module(igniter)
      pages = pages(igniter.args.options[:pages])

      with :ok <- check_pages(pages),
           :ok <- loaded(resource),
           {true, igniter} <- shell?(igniter, web),
           {:ok, ctx} <- context(igniter, resource, web, pages),
           {:ok, router, igniter} <- router(igniter) do
        igniter
        |> Gen.add_ash_phoenix(ctx.domain)
        |> create_pages(ctx)
        |> add_routes(router, ctx)
        |> add_nav(ctx)
        |> create_test(ctx)
      else
        {:error, message} ->
          Igniter.add_issue(igniter, message)

        {false, igniter} ->
          Igniter.add_issue(
            igniter,
            "O shell do admin não existe. Rode `mix hidra.admin.install --yes` antes."
          )

        {:error, igniter, message} ->
          Igniter.add_issue(igniter, message)
      end
    end

    # Nome completo de um módulo já compilado vale como está; senão, recebe o prefixo do app.
    defp resource(igniter, name) do
      module = Module.concat([name])
      if Code.ensure_loaded?(module), do: module, else: Domain.module(igniter, name)
    end

    defp pages(nil), do: @pages
    defp pages(csv), do: String.split(csv, ",", trim: true)

    defp check_pages(pages) do
      case pages -- @pages do
        [] ->
          if "index" in pages,
            do: :ok,
            else:
              {:error, "--pages precisa incluir index (as outras páginas voltam para a lista)."}

        unknown ->
          {:error,
           "Página desconhecida: #{Enum.join(unknown, ", ")}. Use #{Enum.join(@pages, ",")}."}
      end
    end

    defp loaded(resource) do
      if Code.ensure_loaded?(resource) and Ash.Resource.Info.resource?(resource),
        do: :ok,
        else:
          {:error,
           "#{inspect(resource)} não está compilado. Rode `mix compile` (ou o crie com `mix hidra.gen.resource`) antes."}
    end

    defp shell?(igniter, web), do: Gen.exists?(igniter, Module.concat(web, "Admin.Nav"))

    defp context(igniter, resource, web, pages) do
      domain = Ash.Resource.Info.domain(resource)
      {plural, singular} = Gen.names(resource)

      with :ok <- check_interface(domain, plural, singular, pages),
           :ok <- check_pagination(resource) do
        {:ok,
         %{
           web: web,
           app: Gen.prefix(igniter),
           resource: resource,
           domain: domain,
           name: resource |> Module.split() |> List.last(),
           plural: plural,
           singular: singular,
           pages: pages,
           title: igniter.args.options[:nav] || humanize(plural),
           path: "/admin/" <> String.replace(plural, "_", "-"),
           read_permission: permission(resource, :read),
           audit?: AshPaperTrail.Resource in Spark.extensions(resource),
           create_permission: permission(resource, :create),
           columns: columns(resource, labels(igniter.args.options[:labels])),
           form_fields: form_fields(resource, labels(igniter.args.options[:labels]))
         }}
      end
    end

    defp check_interface(domain, plural, singular, pages) do
      needed =
        [{:"list_#{plural}", "index"}, {:"get_#{singular}", "index"}] ++
          [
            {:"create_#{singular}", "form"},
            {:"update_#{singular}", "form"},
            {:"destroy_#{singular}", "destroy"}
          ]

      missing =
        for {name, page} <- needed, page in pages, not defined?(domain, name), do: name

      if missing == [],
        do: :ok,
        else:
          {:error,
           "#{inspect(domain)} não tem a code interface #{Enum.map_join(missing, ", ", &inspect/1)}. " <>
             "Acrescente `define` no domain (o `mix hidra.gen.resource` gera estes nomes)."}
    end

    defp defined?(domain, name),
      do: Enum.any?(domain.__info__(:functions), fn {function, _arity} -> function == name end)

    defp check_pagination(resource) do
      case Ash.Resource.Info.primary_action(resource, :read) do
        %{pagination: %{offset?: true}} ->
          :ok

        _ ->
          {:error,
           "A read primária de #{inspect(resource)} não pagina por offset. Acrescente " <>
             "`pagination offset?: true, required?: false, default_limit: 25` a ela."}
      end
    end

    # Só permissão do catálogo protege a rota; `public`, `own` e `internal` ficam com `admin_access`.
    defp permission(resource, action) do
      case Permissions.permission_for(resource, action) do
        permission when permission in [nil, :public, :internal, :own] -> nil
        permission -> permission
      end
    end

    # `--labels note:Nota,email:E-mail` vira %{"note" => "Nota", ...}.
    defp labels(nil), do: %{}

    defp labels(csv) do
      csv
      |> String.split(",", trim: true)
      |> Map.new(fn pair ->
        [field, label] = String.split(pair, ":", parts: 2)
        {String.trim(field), String.trim(label)}
      end)
    end

    defp label(labels, name), do: labels[to_string(name)] || humanize(name)

    defp columns(resource, labels) do
      resource
      |> Ash.Resource.Info.public_attributes()
      |> Enum.reject(&(&1.name in @skip_columns or &1.sensitive? or &1.primary_key?))
      |> Enum.map(&%{name: &1.name, label: label(labels, &1.name)})
    end

    defp form_fields(resource, labels) do
      create = accepted(resource, :create)
      update = accepted(resource, :update)

      (create ++ update)
      |> Enum.uniq()
      |> Enum.map(fn name ->
        attribute = Ash.Resource.Info.attribute(resource, name)
        {type, options} = input(attribute)

        %{
          name: name,
          label: label(labels, name),
          type: type,
          options: options,
          only:
            cond do
              name in create and name in update -> nil
              name in create -> :new
              true -> :edit
            end
        }
      end)
    end

    defp accepted(resource, type) do
      case Ash.Resource.Info.primary_action(resource, type) do
        %{accept: accept} -> accept
        _ -> []
      end
    end

    defp input(%{type: Ash.Type.Boolean}), do: {"select", [{"Sim", true}, {"Não", false}]}

    defp input(%{type: type}) when type in [Ash.Type.Integer, Ash.Type.Float, Ash.Type.Decimal],
      do: {"number", []}

    defp input(%{type: Ash.Type.Date}), do: {"date", []}

    defp input(%{type: type})
         when type in [Ash.Type.UtcDatetime, Ash.Type.UtcDatetimeUsec, Ash.Type.DateTime],
         do: {"datetime-local", []}

    defp input(%{type: Ash.Type.Atom, constraints: constraints}) do
      case constraints[:one_of] do
        nil -> {"text", []}
        values -> {"select", Enum.map(values, &{humanize(&1), &1})}
      end
    end

    defp input(%{type: type}) do
      if function_exported?(type, :values, 0),
        do: {"select", Enum.map(type.values(), &{humanize(&1), &1})},
        else: {"text", []}
    end

    defp humanize(name),
      do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()

    defp router(igniter) do
      case Phoenix.list_routers(igniter) do
        {igniter, [router]} ->
          {:ok, router, igniter}

        {igniter, _} ->
          {:error, igniter, "O admin é gerado para projeto com um router Phoenix só."}
      end
    end

    defp assigns(ctx) do
      Map.to_list(ctx)
      |> Keyword.merge(
        web: inspect(ctx.web),
        app: inspect(ctx.app),
        domain: inspect(ctx.domain),
        domain_short: ctx.domain |> Module.split() |> List.last(),
        resource: inspect(ctx.resource),
        resource_short: ctx.resource |> Module.split() |> List.last()
      )
    end

    defp create_pages(igniter, ctx) do
      live = &Module.concat([ctx.web, "Admin", "#{ctx.name}Live", &1])

      [{"index", "Index"}, {"show", "Show"}, {"form", "Form"}]
      |> Enum.filter(fn {page, _} -> page in ctx.pages end)
      |> Enum.reduce(igniter, fn {page, module}, igniter ->
        Igniter.create_new_file(
          igniter,
          ProjectModule.proper_location(igniter, live.(module)),
          Template.render("admin/liveview/#{page}_live.ex.eex", assigns(ctx), :hidra_admin),
          on_exists: :skip
        )
      end)
    end

    defp add_routes(igniter, router, ctx) do
      path = String.replace_prefix(ctx.path, "/admin", "")
      live = "#{ctx.name}Live"

      routes =
        ["live #{inspect(path)}, #{live}.Index, :index"] ++
          if("form" in ctx.pages, do: ["live \"#{path}/new\", #{live}.Form, :new"], else: []) ++
          if("show" in ctx.pages, do: ["live \"#{path}/:id\", #{live}.Show, :show"], else: []) ++
          if("form" in ctx.pages,
            do: ["live \"#{path}/:id/edit\", #{live}.Form, :edit"],
            else: []
          )

      Gen.add_admin_routes(igniter, router, routes)
    end

    defp add_nav(igniter, ctx) do
      item =
        "%{label: #{inspect(ctx.title)}, path: #{inspect(ctx.path)}, " <>
          "permission: #{inspect(ctx.read_permission || :admin_access)}, group: nil}"

      Gen.add_nav_item(igniter, Module.concat(ctx.web, "Admin.Nav"), ctx.path, item)
    end

    defp create_test(igniter, ctx) do
      conn_case = Module.concat(ctx.web, ConnCase)

      case Gen.exists?(igniter, conn_case) do
        {true, igniter} ->
          Igniter.create_new_file(
            igniter,
            ProjectModule.proper_location(
              igniter,
              Module.concat([ctx.web, "Admin", "#{ctx.name}LiveTest"]),
              :test
            ),
            Template.render(
              "admin/liveview/resource_live_test.exs.eex",
              assigns(Map.put(ctx, :conn_case, inspect(conn_case))),
              :hidra_admin
            ),
            on_exists: :skip
          )

        {false, igniter} ->
          Igniter.add_notice(
            igniter,
            "Hidra: sem #{inspect(conn_case)}, o teste do admin não foi gerado."
          )
      end
    end
  end
end
