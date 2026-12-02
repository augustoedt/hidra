defmodule Hidra.Plug.CorsTest do
  use ExUnit.Case, async: true

  import Plug.Test
  import Plug.Conn

  alias Hidra.Plug.Cors

  @opts [origins: ["https://app.exemplo.com"]]

  defp call(method, origin) do
    method
    |> conn("/rpc/run")
    |> then(&if(origin, do: put_req_header(&1, "origin", origin), else: &1))
    |> Cors.call(Cors.init(@opts))
  end

  test "origem declarada recebe a própria origem, nunca *" do
    conn = call(:post, "https://app.exemplo.com")
    assert get_resp_header(conn, "access-control-allow-origin") == ["https://app.exemplo.com"]
    assert get_resp_header(conn, "vary") == ["origin"]
    refute conn.halted
  end

  test "origem não declarada não recebe cabeçalho de CORS" do
    conn = call(:post, "https://outro.exemplo.com")
    assert get_resp_header(conn, "access-control-allow-origin") == []
  end

  test "preflight de origem declarada termina com 204 e os métodos e cabeçalhos" do
    conn = call(:options, "https://app.exemplo.com")
    assert conn.halted
    assert conn.status == 204
    assert [headers] = get_resp_header(conn, "access-control-allow-headers")
    assert headers =~ "authorization"
  end

  test "sem origens configuradas, nada é liberado" do
    conn =
      :post
      |> conn("/rpc/run")
      |> put_req_header("origin", "https://app.exemplo.com")
      |> Cors.call(Cors.init(origins: []))

    assert get_resp_header(conn, "access-control-allow-origin") == []
  end
end
