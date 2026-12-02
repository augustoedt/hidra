if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Modules.Typescript.Gen do
    @moduledoc """
    O que o módulo typescript acrescenta ao `hidra.gen.resource --rpc` (`Hidra.Module.gen_context/2`):
    o `AshTypescript.Resource` no resource, as actions no `typescript_rpc` do domain (uma função
    TypeScript por action) e o teste do RPC. Depois, `mix ash_typescript.codegen` gera o TypeScript.
    """

    alias Ash.Resource.Igniter, as: ResourceIgniter
    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.{Common, Function}
    alias Igniter.Project.Deps
    alias Igniter.Project.Module, as: ProjectModule

    require Common

    @doc "Expõe o resource no RPC quando o gerador recebe `--rpc`."
    @spec context(Igniter.t(), map()) :: {Igniter.t(), map()} | {:error, String.t()}
    def context(igniter, ctx) do
      cond do
        !ctx.options[:rpc] ->
          {igniter, ctx}

        !Deps.has_dep?(igniter, :ash_typescript) ->
          {:error,
           "--rpc precisa do módulo typescript: mix hidra.install --with typescript --yes."}

        true ->
          {expose(igniter, ctx), %{ctx | extra_tests: ctx.extra_tests <> tests(igniter, ctx)}}
      end
    end

    defp expose(igniter, ctx) do
      igniter
      |> extension(ctx.resource, Ash.Resource, AshTypescript.Resource)
      |> type_name(ctx)
      |> extension(ctx.domain, Ash.Domain, AshTypescript.Rpc)
      |> rpc_actions(ctx)
    end

    defp extension(igniter, module, type, extension) do
      if Gen.source(igniter, module) =~ inspect(extension),
        do: igniter,
        else: Spark.Igniter.add_extension(igniter, module, type, :extensions, extension)
    end

    defp type_name(igniter, ctx) do
      if Gen.source(igniter, ctx.resource) =~ ~r/^\s*typescript\s+do\b/m,
        do: igniter,
        else:
          ResourceIgniter.add_block(
            igniter,
            ctx.resource,
            :typescript,
            "type_name #{inspect(ctx.short)}\n"
          )
    end

    # Nomes iguais aos da code interface (`list_posts`, `create_post`...).
    defp actions(ctx) do
      """
      resource #{inspect(ctx.resource)} do
        rpc_action :list_#{ctx.plural}, :read
        rpc_action :get_#{ctx.singular}, :read, get_by: [:id]
        rpc_action :create_#{ctx.singular}, :create
        rpc_action :update_#{ctx.singular}, :update
        rpc_action :destroy_#{ctx.singular}, :destroy
      end
      """
    end

    defp rpc_actions(igniter, ctx) do
      exposed = ~r/resource\(?\s*#{Regex.escape(inspect(ctx.resource))}\)?\s+do\s+rpc_action/

      if Gen.source(igniter, ctx.domain) =~ exposed,
        do: igniter,
        else:
          ProjectModule.find_and_update_module!(
            igniter,
            ctx.domain,
            &put_actions(&1, actions(ctx))
          )
    end

    defp put_actions(zipper, code) do
      with {:ok, block} <-
             Function.move_to_function_call_in_current_scope(zipper, :typescript_rpc, 1),
           {:ok, block} <- Common.move_to_do_block(block) do
        {:ok, Common.add_code(block, code)}
      else
        _ -> {:ok, Common.add_code(zipper, "typescript_rpc do\n#{code}end\n")}
      end
    end

    # O teste chama o `Hidra.Rpc` com o ator no conn, como o controller do RPC faz depois do plug do
    # token. Com tenant, prova que o tenant mandado pelo cliente é ignorado.
    defp tests(igniter, ctx) do
      app = Igniter.Project.Application.app_name(igniter)

      tenant_test =
        if ctx.options[:tenant] do
          """

              test "o tenant mandado pelo cliente é ignorado" do
                params = %{"action" => "create_#{ctx.singular}", "input" => rpc_input(), "fields" => ["id"], "tenant" => Ash.UUID.generate()}
                assert %{"success" => true} = rpc(writer(), params)
                assert {:ok, [_]} = Ash.read(#{ctx.short}, opts(writer()))
              end
          """
        else
          ""
        end

      """

        describe "RPC (ash_typescript)" do
          defp rpc(actor, params) do
            conn =
              Plug.Test.conn(:post, "/rpc/run")
              |> Ash.PlugHelpers.set_actor(actor)
              |> Ash.PlugHelpers.set_tenant(Process.get(:tenant))

            Hidra.Rpc.run(#{inspect(app)}, conn, params)
          end

          # O RPC recebe os campos em camelCase (input_field_formatter).
          defp rpc_input do
            Map.new(input(), fn {key, value} ->
              [first | rest] = key |> to_string() |> String.split("_")
              {Enum.join([first | Enum.map(rest, &String.capitalize/1)]), value}
            end)
          end

          test "cria e lista pelo RPC" do
            create = %{"action" => "create_#{ctx.singular}", "input" => rpc_input(), "fields" => ["id"]}
            assert %{"success" => true} = rpc(writer(), create)

            assert %{"success" => true, "data" => [_ | _]} =
                     rpc(writer(), %{"action" => "list_#{ctx.plural}", "fields" => ["id"]})
          end

          # O mesmo RPC pelo canal (WebSocket): o ator e o tenant vêm do socket, como no UserSocket.
          test "pelo canal, com o ator do socket" do
            create = %{"action" => "create_#{ctx.singular}", "input" => rpc_input(), "fields" => ["id"]}
            socket = %Phoenix.Socket{assigns: %{ash_actor: writer(), ash_tenant: Process.get(:tenant)}}
            assert %{"success" => true} = Hidra.Rpc.run(#{inspect(app)}, socket, create)

            anonymous = %Phoenix.Socket{assigns: %{ash_actor: nil, ash_tenant: Process.get(:tenant)}}
            assert %{"success" => false} = Hidra.Rpc.run(#{inspect(app)}, anonymous, create)
          end

          test "sem ator, o RPC recusa a criação" do
            create = %{"action" => "create_#{ctx.singular}", "input" => rpc_input(), "fields" => ["id"]}
            assert %{"success" => false} = rpc(nil, create)
          end
      #{tenant_test}  end
      """
    end
  end
end
