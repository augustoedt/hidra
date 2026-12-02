if Code.ensure_loaded?(Plug.Conn) and Code.ensure_loaded?(AshAuthentication.Plug.Helpers) do
  defmodule Hidra.Account.Token do
    @moduledoc """
    A conta de um token do login (o do `Authorization: Bearer`), com a mesma validação do HTTP:
    assinatura, propósito do token e, com `require_token_presence_for_authentication?`, o token
    ainda guardado (revogado no logout não vale). Usado onde não há conn, como o connect do socket.
    """

    alias AshAuthentication.Plug.Helpers

    @doc "`{:ok, conta}` para um token válido; `:error` para inválido, vencido ou revogado."
    @spec user(atom(), String.t()) :: {:ok, struct()} | :error
    def user(otp_app, token) when is_binary(token) do
      conn = %Plug.Conn{req_headers: [{"authorization", "Bearer " <> token}]}

      case Helpers.retrieve_from_bearer(conn, otp_app).assigns[:current_user] do
        nil -> :error
        user -> {:ok, user}
      end
    end

    def user(_otp_app, _token), do: :error
  end
end
