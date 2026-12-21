if Code.ensure_loaded?(Plug.Conn) do
  defmodule Hidra.Access.Plug do
    @moduledoc """
    Plug da fronteira de autorização (`docs/spec/02-rbac.md`): em toda requisição, carrega o papel
    do usuário autenticado (uma vez, com o ator de sistema) e monta o `current_scope`.

        pipeline :browser do
          ...
          plug :load_from_session          # AshAuthentication.Phoenix: põe current_user
          plug Hidra.Access.Plug, scope: MeuApp.Scope
        end

    Com o módulo tenant, o scope leva o tenant da conta (`current_tenant`). Conta suspensa é
    tratada como sem sessão: `current_user` e o ator do scope ficam `nil`. A web
    chama as code interfaces com `scope: conn.assigns.current_scope`.
    """

    @behaviour Plug

    import Plug.Conn

    alias Hidra.Access.{Session, Tenant}

    @impl Plug
    def init(opts), do: Keyword.fetch!(opts, :scope)

    @impl Plug
    def call(conn, scope) do
      {user, conn} =
        case Session.load_active(conn.assigns[:current_user]) do
          {:ok, user} -> {user, conn}
          {:error, :refused} -> {nil, conn}
          # O papel não pôde ser lido (banco fora): sem acesso, mas o `GET /api/session` responde
          # 503 em vez de 401 (`hidra_session_unavailable`).
          {:error, :unavailable} -> {nil, assign(conn, :hidra_session_unavailable, true)}
        end

      tenant = Tenant.of(user)

      # O AshJsonApi lê o ator e o tenant do conn (`Ash.PlugHelpers`): os mesmos do scope, com o
      # papel carregado e `nil` para conta suspensa.
      conn
      |> assign(:current_user, user)
      |> assign(:current_scope, struct(scope, current_user: user, current_tenant: tenant))
      |> Ash.PlugHelpers.set_actor(user)
      |> Ash.PlugHelpers.set_tenant(tenant)
    end
  end

  defmodule Hidra.Access.Plug.RequirePermission do
    @moduledoc """
    Barra a requisição sem a permissão (403), para rotas que não passam por uma action, como um
    download. Rotas que chamam actions não precisam dele: a policy já nega.

        plug Hidra.Access.Plug.RequirePermission, permission: :users_manage
    """

    @behaviour Plug

    import Plug.Conn

    @impl Plug
    def init(opts), do: Keyword.fetch!(opts, :permission)

    @impl Plug
    def call(conn, permission) do
      if Hidra.Access.can?(conn.assigns[:current_user], permission) do
        conn
      else
        conn |> send_resp(403, "requer a permissão #{permission}") |> halt()
      end
    end
  end
end
