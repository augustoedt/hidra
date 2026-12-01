if Code.ensure_loaded?(Plug.Conn) and Code.ensure_loaded?(AshAuthentication.Plug.Helpers) do
  defmodule Hidra.Account.Plug.Bearer do
    @moduledoc """
    Lê o token do cabeçalho `Authorization: Bearer <token>` (o que o login pela API devolve) e
    põe a conta em `current_user` e como ator do Ash, para a JSON:API.

        pipeline :api do
          plug :accepts, ["json"]
          plug Hidra.Account.Plug.Bearer, otp_app: :meu_app
        end

    É o `retrieve_from_bearer` do AshAuthentication (guia Get Started, seção do `AshAuthentication.Plug`),
    sem depender do AshAuthentication.Phoenix. Com o rbac, o `Hidra.Access.Plug` vem depois e
    troca o ator pela conta com o papel carregado.
    """

    @behaviour Plug

    alias AshAuthentication.Plug.Helpers

    @impl Plug
    def init(opts), do: Keyword.fetch!(opts, :otp_app)

    @impl Plug
    def call(conn, otp_app) do
      conn = Helpers.retrieve_from_bearer(conn, otp_app)
      Ash.PlugHelpers.set_actor(conn, conn.assigns[:current_user])
    end
  end
end
