if Code.ensure_loaded?(Plug.Conn) do
  defmodule Hidra.Plug.ClientIp do
    @moduledoc """
    Põe o IP do cliente no contexto do Ash (`ip_address`), para o limite das actions de
    autenticação contar por lugar (`Hidra.RateLimit.auth_key/2`). As actions do AshAuthentication
    recebem esse contexto (`Ash.PlugHelpers.get_context/1`).

        # endpoint, antes do router
        plug Hidra.Plug.ClientIp

    Atrás de um proxy, o `remote_ip` é o do proxy: use um plug que leia o `x-forwarded-for` do
    proxy confiável (por exemplo, `RemoteIp`) antes deste.
    """

    @behaviour Plug

    @impl Plug
    def init(opts), do: opts

    @impl Plug
    def call(conn, _opts) do
      ip = conn.remote_ip |> :inet.ntoa() |> to_string()
      context = Ash.PlugHelpers.get_context(conn) || %{}
      Ash.PlugHelpers.set_context(conn, Map.put(context, :ip_address, ip))
    end
  end
end
