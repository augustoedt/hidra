if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Gen.Igniter do
    @moduledoc """
    Edições de código comuns aos geradores do Hidra (`docs/spec/09-geradores.md`).

    Os helpers localizam módulos pelo nome, sem depender da config carregada: o
    `Ash.Domain.Igniter.add_new_code_interface/5` só edita domains que acha em `:ash_domains` da VM,
    e silenciosamente não faz nada quando a config não foi carregada.
    """

    alias Igniter.Code.{Common, Function}
    alias Igniter.Project.Module, as: ProjectModule

    @doc "Prefixo do app (`MeuApp`)."
    @spec prefix(Igniter.t()) :: module()
    def prefix(igniter), do: ProjectModule.module_name_prefix(igniter)

    @doc """
    Módulos ligados no projeto: `config :hidra, modules` lido do `config/config.exs` do projeto
    (no rewrite do Igniter), com as dependências; sem a config, todos os carregados.
    """
    @spec enabled_modules(Igniter.t()) :: [atom()]
    def enabled_modules(igniter) do
      case declared_modules(igniter) do
        nil -> Hidra.Modules.names()
        modules -> modules
      end
    end

    @doc "Módulos declarados em `config :hidra, modules` (resolvidos), ou `nil` sem a config."
    @spec declared_modules(Igniter.t()) :: [atom()] | nil
    def declared_modules(igniter) do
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

    @doc """
    Põe `@moduledoc` logo depois do `defmodule`, se o módulo não tiver: o código gerado passa no
    Credo estrito do projeto (`Readability.ModuleDoc`).
    """
    @spec add_moduledoc(Igniter.t(), module(), String.t()) :: Igniter.t()
    def add_moduledoc(igniter, module, text) do
      path = ProjectModule.proper_location(igniter, module)

      Igniter.update_elixir_file(igniter, path, fn zipper ->
        source = zipper |> Sourceror.Zipper.topmost_root() |> Sourceror.to_string()

        if source =~ "@moduledoc" do
          {:ok, zipper}
        else
          new =
            Regex.replace(
              ~r/(defmodule #{Regex.escape(inspect(module))} do\n)/,
              source,
              "\\1  @moduledoc #{inspect(text)}\n\n",
              global: false
            )

          {:ok, new |> Sourceror.parse_string!() |> Sourceror.Zipper.zip()}
        end
      end)
    end

    @doc "Implementações dos módulos ligados que exportam `callback/arity`."
    @spec hooks(Igniter.t(), atom(), non_neg_integer()) :: [module()]
    def hooks(igniter, callback, arity) do
      enabled = enabled_modules(igniter)

      Hidra.Modules.loaded()
      |> Enum.filter(&(&1.name() in enabled and function_exported?(&1, callback, arity)))
    end

    @doc "Módulo do catálogo de permissões (`<App>.Access.Permission`)."
    @spec catalog(Igniter.t()) :: module()
    def catalog(igniter), do: Module.concat([prefix(igniter), Access, Permission])

    @doc "Conteúdo atual do arquivo de um módulo: o editado nesta execução, ou o do disco (ou `\"\"`)."
    @spec source(Igniter.t(), module()) :: String.t()
    def source(igniter, module) do
      path = ProjectModule.proper_location(igniter, module)

      # Arquivo que o Igniter ainda não abriu nesta execução está só no disco.
      case Rewrite.source(igniter.rewrite, path) do
        {:ok, source} -> Rewrite.Source.get(source, :content)
        _ -> if File.regular?(path), do: File.read!(path), else: ""
      end
    end

    @doc "Se o módulo existe no projeto."
    @spec exists?(Igniter.t(), module()) :: {boolean(), Igniter.t()}
    def exists?(igniter, module) do
      {exists?, igniter} = ProjectModule.module_exists(igniter, module)
      {exists?, igniter}
    end

    @doc """
    Acrescenta `define` ao `resource` do domain, se o nome ainda não existe. Cria o bloco
    `resource X do ... end` quando o resource está declarado em linha (`resource X`).
    """
    @spec add_define(Igniter.t(), module(), module(), atom(), String.t()) :: Igniter.t()
    def add_define(igniter, domain, resource, name, definition) do
      if source(igniter, domain) =~ ~r/define\(?\s*#{inspect(name)}\b/ do
        igniter
      else
        ProjectModule.find_and_update_module!(
          igniter,
          domain,
          &put_define(&1, resource, definition)
        )
      end
    end

    defp put_define(zipper, resource, definition) do
      with {:ok, zipper} <-
             Function.move_to_function_call_in_current_scope(zipper, :resources, 1),
           {:ok, zipper} <- Common.move_to_do_block(zipper),
           {:ok, zipper} <-
             Function.move_to_function_call_in_current_scope(
               zipper,
               :resource,
               [1, 2],
               &Function.argument_equals?(&1, 0, resource)
             ) do
        add_to_resource(zipper, resource, definition)
      else
        _ -> {:ok, zipper}
      end
    end

    # `resource X` em linha vira bloco; num bloco, o define entra no fim.
    defp add_to_resource(zipper, resource, definition) do
      if Function.function_call?(zipper, :resource, 1) do
        block = Sourceror.parse_string!("resource #{inspect(resource)} do\n#{definition}\nend")
        {:ok, Common.replace_code(zipper, block)}
      else
        with {:ok, zipper} <- Common.move_to_do_block(zipper),
             do: {:ok, Common.add_code(zipper, definition)}
      end
    end

    @doc """
    Acrescenta rotas `live` à live session `:hidra_admin` do router (as que ainda não estão lá).
    """
    @spec add_admin_routes(Igniter.t(), module(), [String.t()]) :: Igniter.t()
    def add_admin_routes(igniter, router, routes) do
      existing = compact(source(igniter, router))

      case Enum.reject(routes, &String.contains?(existing, compact(&1))) do
        [] ->
          igniter

        missing ->
          ProjectModule.find_and_update_module!(igniter, router, &put_routes(&1, missing))
      end
    end

    defp put_routes(zipper, routes) do
      with {:ok, zipper} <-
             Function.move_to_function_call(
               zipper,
               :ash_authentication_live_session,
               [2, 3],
               &Function.argument_equals?(&1, 0, :hidra_admin)
             ),
           {:ok, zipper} <- Common.move_to_do_block(zipper) do
        {:ok, Common.add_code(zipper, Enum.join(routes, "\n"))}
      else
        _ ->
          {:warning,
           "Não achei a live session :hidra_admin; acrescente ao router:\n" <>
             Enum.join(routes, "\n")}
      end
    end

    @doc """
    Acrescenta um item ao `@items` do menu do admin, se o caminho ainda não está lá.
    """
    @spec add_nav_item(Igniter.t(), module(), String.t(), String.t()) :: Igniter.t()
    def add_nav_item(igniter, nav, path, item) do
      if source(igniter, nav) =~ ~s(path: #{inspect(path)}) do
        igniter
      else
        Igniter.update_file(igniter, ProjectModule.proper_location(igniter, nav), fn source ->
          Rewrite.Source.update(
            source,
            :content,
            insert_item(Rewrite.Source.get(source, :content), item)
          )
        end)
      end
    end

    # Insere antes do `]` que fecha `@items [`.
    defp insert_item(content, item) do
      [head, tail] = String.split(content, "@items [", parts: 2)
      [items, rest] = String.split(tail, ~r/\n\s*\]/, parts: 2, include_captures: false)
      separator = if String.trim(items) == "", do: "\n    ", else: ",\n    "
      # Formata já na inserção: senão a próxima rodada reformataria um item longo.
      (head <> "@items [" <> String.trim_trailing(items) <> separator <> item <> "\n  ]" <> rest)
      |> Code.format_string!()
      |> IO.iodata_to_binary()
      |> Kernel.<>("\n")
    end

    @doc """
    Acrescenta um módulo às `exports` do `use Boundary` de `root` (relativo a ele: `Accounts`).
    Não faz nada se o módulo não usa Boundary ou se já exporta o nome.
    """
    @spec add_boundary_export(Igniter.t(), module(), String.t()) :: Igniter.t()
    def add_boundary_export(igniter, root, relative) do
      source = source(igniter, root)

      if source =~ "use Boundary" do
        ProjectModule.find_and_update_module!(igniter, root, &put_export(&1, relative))
      else
        igniter
      end
    end

    defp put_export(zipper, relative) do
      quoted = Sourceror.parse_string!(relative)

      # `use Boundary, deps: [...], exports: [...]`: o segundo argumento é a lista de opções.
      with {:ok, use} <- Igniter.Code.Module.move_to_use(zipper, Boundary),
           {:ok, opts} <- Function.move_to_nth_argument(use, 1),
           {:ok, opts} <-
             Igniter.Code.Keyword.set_keyword_key(opts, :exports, [quoted], fn exports ->
               Igniter.Code.List.append_new_to_list(exports, quoted)
             end) do
        {:ok, opts}
      else
        _ -> {:ok, zipper}
      end
    end

    # O formatador do projeto pode pôr parênteses e quebrar linhas: compara sem eles.
    defp compact(code), do: String.replace(code, ~r/[\s()]/, "")

    @doc """
    Acrescenta a extensão AshPhoenix ao domain (`form_to_<define>`). Edita o `use Ash.Domain`
    direto: o `ash.extend` só aceita extensão carregada, e o AshPhoenix é dependência do projeto.
    """
    @spec add_ash_phoenix(Igniter.t(), module()) :: Igniter.t()
    def add_ash_phoenix(igniter, domain) do
      if source(igniter, domain) =~ "AshPhoenix",
        do: igniter,
        else: Spark.Igniter.add_extension(igniter, domain, Ash.Domain, :extensions, AshPhoenix)
    end

    @doc "Linha `use` dos testes gerados: o `DataCase` do projeto, se existir, ou `ExUnit.Case`."
    @spec use_case(Igniter.t()) :: {String.t(), Igniter.t()}
    def use_case(igniter) do
      data_case = Module.concat(prefix(igniter), DataCase)
      {data_case?, igniter} = exists?(igniter, data_case)

      if data_case?,
        do: {"use #{inspect(data_case)}, async: true", igniter},
        else: {"use ExUnit.Case, async: false", igniter}
    end

    # Opções das chamadas do teste: com tenant (`ctx.test_tenant`, um resource), cria um tenant por
    # teste e passa em todas as chamadas.
    defp tenant_setup(ctx) do
      case Map.get(ctx, :test_tenant) do
        nil ->
          "  defp opts(actor), do: [actor: actor]\n"

        tenant ->
          """
            setup do
              tenant = Ash.Seed.seed!(#{inspect(tenant)}, %{name: "Cliente A", slug: "a-\#{System.unique_integer([:positive])}"})
              Process.put(:tenant, tenant.id)
          #{Map.get(ctx, :test_setup, "")}    :ok
            end

            defp opts(actor), do: [actor: actor, tenant: Process.get(:tenant)]
          """
      end
    end

    @doc """
    Teste de acesso do resource gerado: `test/<app>/<domain>/<singular>_test.exs`, com
    `create/1` (entrada do `Ash.Generator`) e o corpo que o módulo dono do acesso escreve.
    """
    @spec create_resource_test(Igniter.t(), map(), String.t()) :: Igniter.t()
    def create_resource_test(igniter, ctx, body) do
      app = Igniter.Project.Application.app_name(igniter)
      domain_dir = ctx.domain |> Module.split() |> List.last() |> Macro.underscore()
      {use_case, igniter} = use_case(igniter)

      Igniter.create_new_file(
        igniter,
        "test/#{app}/#{domain_dir}/#{ctx.singular}_test.exs",
        """
        defmodule #{inspect(ctx.resource)}Test do
          @moduledoc false
          #{use_case}

          alias #{inspect(ctx.resource)}

        #{tenant_setup(ctx)}
          defp input,
            do: #{ctx.short} |> Ash.Generator.action_input(:create) |> Enum.at(0) |> Map.merge(#{Map.get(ctx, :input_extra, "%{}")})

          defp create(actor) do
            #{ctx.short}
            |> Ash.Changeset.for_create(:create, input(), opts(actor))
            |> Ash.create()
          end

        #{body}#{Map.get(ctx, :extra_tests, "")}
        end
        """,
        on_exists: :skip
      )
    end

    @doc """
    `--rate-limit 30/min` dos geradores (módulo ratelimit): a extensão `AshRateLimiter` no resource
    e a linha da action no bloco `rate_limit` (com o `backend <App>.Hammer` quando o bloco é novo).
    Sem o módulo ratelimit ligado, ou com o texto inválido, devolve o erro com a correção.
    """
    @spec add_rate_limit(Igniter.t(), module(), atom(), String.t() | nil) ::
            Igniter.t() | {:error, String.t()}
    def add_rate_limit(igniter, _resource, _action, nil), do: igniter

    def add_rate_limit(igniter, resource, action, text) do
      cond do
        :ratelimit not in enabled_modules(igniter) ->
          {:error,
           "--rate-limit é do módulo ratelimit, que não está ligado: rode `mix hidra.ratelimit.install --yes`."}

        Hidra.RateLimit.parse(text) == :error ->
          {:error,
           "--rate-limit #{text} não é válido: use quantidade/período, como 30/min (s, min, h, dia)."}

        true ->
          {:ok, limit, per} = Hidra.RateLimit.parse(text)
          rate_limit_line(igniter, resource, action, "limit: #{limit}, per: #{per}")
      end
    end

    # O `use` do resource: `Hidra.Resource` (com o rbac) ou `Ash.Resource`.
    defp base(source),
      do: if(source =~ ~r/use\s+Hidra\.Resource\b/, do: Hidra.Resource, else: Ash.Resource)

    defp rate_limit_line(igniter, resource, action, opts) do
      source = source(igniter, resource)
      line = "action #{inspect(action)}, #{opts}"

      cond do
        Regex.match?(~r/action\(?\s*#{inspect(action)},\s*limit:/, source) ->
          igniter

        Regex.match?(~r/^\s*rate_limit\s+do\b/m, source) ->
          Ash.Resource.Igniter.add_block(igniter, resource, :rate_limit, line)

        true ->
          igniter
          |> Spark.Igniter.add_extension(resource, base(source), :extensions, AshRateLimiter)
          |> Ash.Resource.Igniter.add_block(
            resource,
            :rate_limit,
            "backend #{inspect(Module.concat(prefix(igniter), Hammer))}\n#{line}"
          )
      end
    end

    @doc "Nome no plural e no singular, em snake_case, a partir do último segmento do módulo."
    @spec names(module()) :: {String.t(), String.t()}
    def names(resource) do
      singular = resource |> Module.split() |> List.last() |> Macro.underscore()
      {plural(singular), singular}
    end

    defp plural(word) do
      cond do
        String.ends_with?(word, "y") -> String.slice(word, 0..-2//1) <> "ies"
        String.ends_with?(word, ["s", "x", "z", "ch", "sh"]) -> word <> "es"
        true -> word <> "s"
      end
    end
  end
end
