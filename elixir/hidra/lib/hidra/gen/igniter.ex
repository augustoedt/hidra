if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Gen.Igniter do
    @moduledoc """
    Edições de código comuns aos geradores do Hidra (`docs/spec/09-geradores.md`).

    Os helpers localizam módulos pelo nome, sem depender da config carregada: o
    `Ash.Domain.Igniter.add_new_code_interface/5` só edita domains que acha em `:ash_domains` da VM,
    e silenciosamente não faz nada quando a config não foi carregada.
    """

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Igniter.Code.{Common, Function}
    alias Igniter.Project.Module, as: ProjectModule

    @doc "Prefixo do app (`MeuApp`)."
    @spec prefix(Igniter.t()) :: module()
    def prefix(igniter), do: ProjectModule.module_name_prefix(igniter)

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
    Acrescenta uma linha ao bloco `permissions` do resource (criando o bloco com `realm`, se
    faltar). Não repete uma linha igual.
    """
    @spec add_permission_line(Igniter.t(), module(), String.t(), atom()) :: Igniter.t()
    def add_permission_line(igniter, resource, line, realm \\ :backoffice) do
      source = source(igniter, resource)

      cond do
        String.contains?(compact(source), compact(line)) ->
          igniter

        Regex.match?(~r/^\s*permissions\s+do\b/m, source) ->
          ResourceIgniter.add_block(igniter, resource, :permissions, line)

        true ->
          ResourceIgniter.add_block(
            igniter,
            resource,
            :permissions,
            "realm #{inspect(realm)}\n#{line}"
          )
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

    @doc "Troca `use Ash.Resource` por `use Hidra.Resource` no módulo."
    @spec use_hidra_resource(Igniter.t(), module()) :: Igniter.t()
    def use_hidra_resource(igniter, resource) do
      ProjectModule.find_and_update_module!(igniter, resource, fn zipper ->
        with {:ok, zipper} <-
               Function.move_to_function_call(zipper, :use, 2, &using_ash_resource?/1),
             {:ok, zipper} <- Function.move_to_nth_argument(zipper, 0) do
          {:ok, Sourceror.Zipper.replace(zipper, Sourceror.parse_string!("Hidra.Resource"))}
        else
          _ -> {:ok, zipper}
        end
      end)
    end

    defp using_ash_resource?(zipper),
      do: Function.argument_matches_predicate?(zipper, 0, &Common.nodes_equal?(&1, Ash.Resource))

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
