if Code.ensure_loaded?(Plug.Conn) do
  defmodule Hidra.Plug.Cors do
    @moduledoc """
    CORS para o front no modo `public` (ADR 0025): só as origens declaradas, nunca `*`.

        # config/runtime.exs (por ambiente)
        config :hidra, cors_origins: ["https://app.exemplo.com", "capacitor://localhost"]

        # endpoint.ex, antes do router
        plug Hidra.Plug.Cors

    Sem origens declaradas (o padrão), não responde nada de CORS: o navegador barra a chamada de
    outra origem, como antes. Origem declarada recebe `access-control-allow-origin` com ela mesma
    (e `vary: origin`); o preflight (`OPTIONS`) termina com 204. O token vai no cabeçalho
    `authorization`, sem cookie, então não há `allow-credentials`.
    """

    @behaviour Plug

    import Plug.Conn

    @methods "GET, POST, PATCH, PUT, DELETE, OPTIONS"
    @headers "authorization, content-type, accept"

    @impl Plug
    def init(opts), do: opts

    @impl Plug
    def call(conn, opts) do
      origins =
        Keyword.get_lazy(opts, :origins, fn -> Application.get_env(:hidra, :cors_origins, []) end)

      with [origin] <- get_req_header(conn, "origin"),
           true <- origin in origins do
        conn
        |> put_resp_header("access-control-allow-origin", origin)
        |> put_resp_header("vary", "origin")
        |> preflight()
      else
        _ -> conn
      end
    end

    defp preflight(%{method: "OPTIONS"} = conn) do
      conn
      |> put_resp_header("access-control-allow-methods", @methods)
      |> put_resp_header("access-control-allow-headers", @headers)
      |> put_resp_header("access-control-max-age", "600")
      |> send_resp(204, "")
      |> halt()
    end

    defp preflight(conn), do: conn
  end
end
