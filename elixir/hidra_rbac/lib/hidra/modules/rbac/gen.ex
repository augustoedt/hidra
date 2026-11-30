if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Modules.Rbac.Gen do
    @moduledoc """
    O que o módulo rbac acrescenta aos geradores do núcleo (`Hidra.Module.gen_resource/2` e
    `gen_action/2`): `Hidra.Resource`, as permissões no catálogo, as linhas do bloco `permissions`
    e o teste de acesso por permissão.
    """

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.{Common, Function}
    alias Igniter.Project.Module, as: ProjectModule

    @doc "Resource gerado: base do Hidra, permissões `<prefixo>_read`/`_manage`, bloco e teste."
    def resource(igniter, ctx) do
      read = :"#{ctx.permissions}_read"
      manage = :"#{ctx.permissions}_manage"

      igniter
      |> then(&if(ctx.created?, do: use_hidra_resource(&1, ctx.resource), else: &1))
      |> Igniter.compose_task("hidra.gen.permission", [
        to_string(read),
        "Ver #{ctx.label}",
        "--area",
        capitalize(ctx.label)
      ])
      |> Igniter.compose_task("hidra.gen.permission", [
        to_string(manage),
        "Gerenciar #{ctx.label}"
      ])
      |> add_permission_line(ctx.resource, "action :read, #{inspect(read)}", ctx.realm)
      |> add_permission_line(
        ctx.resource,
        "action [:create, :update, :destroy], #{inspect(manage)}",
        ctx.realm
      )
      |> Gen.create_resource_test(ctx, test_body(ctx, read, manage))
    end

    defp capitalize(<<first::utf8, rest::binary>>), do: String.upcase(<<first::utf8>>) <> rest

    @doc "Action gerada: a linha no bloco `permissions` (`--permission`, `--public` ou `--own`)."
    def action(igniter, %{resource: resource, name: name, opts: opts}) do
      cond do
        opts[:public] ->
          add_permission_line(igniter, resource, "public [#{inspect(name)}]")

        opts[:own] ->
          add_permission_line(igniter, resource, "own [#{inspect(name)}]")

        permission = opts[:permission] ->
          igniter
          |> Igniter.compose_task("hidra.gen.permission", [permission])
          |> add_permission_line(resource, "action #{inspect(name)}, :#{permission}")

        true ->
          {:error,
           "Informe quem pode chamar #{inspect(name)}: --permission <nome>, --public ou --own " <>
             "(rbac/every-action-covered exige toda action no bloco permissions)."}
      end
    end

    @doc """
    Acrescenta uma linha ao bloco `permissions` do resource (criando o bloco com `realm`, se
    faltar). Não repete uma linha igual.
    """
    @spec add_permission_line(Igniter.t(), module(), String.t(), atom()) :: Igniter.t()
    def add_permission_line(igniter, resource, line, realm \\ :backoffice) do
      source = Gen.source(igniter, resource)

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

    # O formatador do projeto pode pôr parênteses e quebrar linhas: compara sem eles.
    defp compact(code), do: String.replace(code, ~r/[\s()]/, "")

    defp test_body(ctx, read, manage) do
      """
      defp actor(permissions), do: %{id: Ash.UUID.generate(), role: %{permissions: permissions}}
      defp writer, do: actor([#{inspect(read)}, #{inspect(manage)}])

      test "sem #{manage} não cria" do
        assert {:error, %Ash.Error.Forbidden{}} = create(actor([]))
      end

      test "com #{manage} cria, e com #{read} lê" do
        assert {:ok, _} = create(actor([#{inspect(manage)}]))
        assert {:ok, [_ | _]} = Ash.read(#{ctx.short}, opts(actor([#{inspect(read)}])))
      end

      test "sem #{read} a leitura vem vazia" do
        assert {:ok, []} = Ash.read(#{ctx.short}, opts(actor([])))
      end
      """
    end
  end
end
