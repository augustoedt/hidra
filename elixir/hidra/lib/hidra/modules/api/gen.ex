if Code.ensure_loaded?(Igniter) do
  defmodule Hidra.Modules.Api.Gen do
    @moduledoc """
    O que o módulo api acrescenta ao `hidra.gen.resource --api` (`Hidra.Module.gen_context/2`):
    liga o AshJsonApi no resource, no domain e no roteador (`mix ash.extend <Resource> json_api`,
    o instalador do próprio AshJsonApi), escreve as rotas no domain (`api/routes-in-domain`) e o
    teste das rotas. Depois, `mix hidra.openapi` atualiza o contrato (`api/contract-versioned`).

    Refs: `ash_json_api/documentation/topics/routing.md`,
    `ash_json_api/documentation/tutorials/getting-started-with-ash-json-api.md`.
    """

    alias Hidra.Gen.Igniter, as: Gen
    alias Igniter.Code.{Common, Function}
    alias Igniter.Libs.Phoenix
    alias Igniter.Project.Deps
    alias Igniter.Project.Module, as: ProjectModule

    require Common

    @doc "Expõe o resource na JSON:API quando o gerador recebe `--api`."
    @spec context(Igniter.t(), map()) :: {Igniter.t(), map()} | {:error, String.t()}
    def context(igniter, ctx) do
      cond do
        !ctx.options[:api] ->
          {igniter, ctx}

        !Deps.has_dep?(igniter, :ash_json_api) ->
          {:error,
           "--api precisa do AshJsonApi: mix igniter.install ash_json_api, depois " <>
             "mix hidra.install --with api --yes."}

        true ->
          expose(igniter, ctx)
      end
    end

    defp expose(igniter, ctx) do
      path = "/" <> String.replace(ctx.plural, "_", "-")

      igniter =
        igniter
        |> Igniter.compose_task("ash.extend", [inspect(ctx.resource), "json_api", "--yes"])
        |> add_routes(ctx.domain, ctx.resource, path)
        |> Igniter.add_notice(
          "Rotas JSON:API de #{inspect(ctx.resource)} em #{path}: rode `mix hidra.openapi` para atualizar priv/openapi.json."
        )

      {igniter, %{ctx | extra_tests: ctx.extra_tests <> tests(igniter, ctx, path)}}
    end

    @routes ~w(index get post patch delete)

    defp add_routes(igniter, domain, resource, path) do
      if Gen.source(igniter, domain) =~ ~s(base_route "#{path}") do
        igniter
      else
        route = """
        base_route #{inspect(path)}, #{inspect(resource)} do
          index :read
          get :read
          post :create
          patch :update
          delete :destroy
        end
        """

        ProjectModule.find_and_update_module!(igniter, domain, &put_route(&1, route))
      end
    end

    # Dentro de `json_api do routes do ... end end`, criando os blocos que faltarem.
    defp put_route(zipper, route) do
      with {:ok, json_api} <-
             Function.move_to_function_call_in_current_scope(zipper, :json_api, 1),
           {:ok, json_api} <- Common.move_to_do_block(json_api) do
        case Function.move_to_function_call_in_current_scope(json_api, :routes, 1) do
          {:ok, routes} ->
            {:ok, routes} = Common.move_to_do_block(routes)
            {:ok, Common.add_code(routes, route)}

          _ ->
            {:ok, Common.add_code(json_api, "routes do\n#{route}end\n")}
        end
      else
        _ -> {:ok, Common.add_code(zipper, "json_api do\nroutes do\n#{route}end\nend\n")}
      end
    end

    defp tests(igniter, ctx, path) do
      router = inspect(Phoenix.web_module_name(igniter, "AshJsonApiRouter"))
      type = ctx.resource |> Module.split() |> List.last() |> Macro.underscore()

      """

        describe "rotas JSON:API (#{Enum.join(@routes, ", ")})" do
          defp api(actor), do: opts(actor) ++ [router: #{router}]

          test "cria pelo POST #{path} e lista pelo GET #{path}" do
            body = %{data: %{type: #{inspect(type)}, attributes: input()}}
            AshJsonApi.Test.post(#{inspect(ctx.domain)}, #{inspect(path)}, body, api(writer()) ++ [status: 201])

            conn = AshJsonApi.Test.get(#{inspect(ctx.domain)}, #{inspect(path)}, api(writer()) ++ [status: 200])
            assert [_ | _] = conn.resp_body["data"]
          end
        end
      """
    end
  end
end
