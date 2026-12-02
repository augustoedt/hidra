defmodule Hidra.RpcTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.UseHidraRpc

  test "Hidra.Rpc descarta o tenant mandado pelo cliente" do
    assert Hidra.Rpc.without_tenant(%{"action" => "list_posts", "tenant" => "outro"}) ==
             %{"action" => "list_posts"}

    assert Hidra.Rpc.without_tenant(%{"action" => "x", tenant: "outro"}) == %{"action" => "x"}
  end

  test "typescript/use-hidra-rpc acusa o AshTypescript.Rpc direto na web" do
    """
    defmodule MeuAppWeb.RpcController do
      def run(conn, params), do: json(conn, AshTypescript.Rpc.run_action(:meu_app, conn, params))
    end
    """
    |> to_source_file("lib/meu_app_web/controllers/rpc_controller.ex")
    |> run_check(UseHidraRpc)
    |> assert_issue(&assert(&1.message =~ "[typescript/use-hidra-rpc]"))
  end

  test "pelo Hidra.Rpc não acusa" do
    """
    defmodule MeuAppWeb.RpcController do
      def run(conn, params), do: json(conn, Hidra.Rpc.run(:meu_app, conn, params))
    end
    """
    |> to_source_file("lib/meu_app_web/controllers/rpc_controller.ex")
    |> run_check(UseHidraRpc)
    |> refute_issues()
  end
end
