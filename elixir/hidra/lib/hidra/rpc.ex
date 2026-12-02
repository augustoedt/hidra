if Code.ensure_loaded?(AshTypescript.Rpc) do
  defmodule Hidra.Rpc do
    @moduledoc """
    Ponto de entrada do RPC do `ash_typescript` no Hidra (ADR 0024): o controller e o canal gerados
    pelo `mix hidra.typescript.install` chamam este módulo, nunca o `AshTypescript.Rpc` direto
    (`typescript/use-hidra-rpc`).

    Pelo HTTP, o `ash_typescript` dá precedência a um `tenant` enviado pelo cliente sobre o tenant
    do conn (`AshTypescript.Rpc.require_tenant_parameters?/0`). No Hidra o tenant vem da conta
    (`tenant/no-tenant-from-params`, ADR 0006): o parâmetro é descartado antes. Pelo Channel o
    `ash_typescript` já usa só o que o socket guarda (`ash_actor`, `ash_tenant`).
    """

    @doc "Roda a action pedida (`POST /rpc/run` ou `\"run\"` no canal)."
    @spec run(atom(), Plug.Conn.t() | Phoenix.Socket.t(), map()) :: map()
    def run(otp_app, conn_or_socket, params),
      do: AshTypescript.Rpc.run_action(otp_app, conn_or_socket, without_tenant(params))

    @doc "Valida a entrada da action sem gravar (`POST /rpc/validate` ou `\"validate\"` no canal)."
    @spec validate(atom(), Plug.Conn.t() | Phoenix.Socket.t(), map()) :: map()
    def validate(otp_app, conn_or_socket, params),
      do: AshTypescript.Rpc.validate_action(otp_app, conn_or_socket, without_tenant(params))

    @doc "Os parâmetros sem o tenant que o cliente tenha mandado."
    @spec without_tenant(map()) :: map()
    def without_tenant(params) when is_map(params), do: Map.drop(params, ["tenant", :tenant])
  end
end
