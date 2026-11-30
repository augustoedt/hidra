if Code.ensure_loaded?(Phoenix.LiveView) do
  defmodule Hidra.Access.LiveAuth do
    @moduledoc """
    `on_mount` da fronteira de autorização no LiveView (`docs/spec/02-rbac.md`).

        live_session :admin,
          on_mount: [
            {MeuAppWeb.LiveUserAuth, :live_user_required},   # AshAuthentication.Phoenix
            {Hidra.Access.LiveAuth, {:load_role, MeuApp.Scope}},
            {Hidra.Access.LiveAuth, {:require_permission, :users_read}}
          ] do
          ...
        end

    `{:load_role, scope}` carrega o papel no mount e o recarrega a cada `handle_event`: a revogação
    de uma permissão vale no próximo evento. Conta suspensa fica sem usuário.
    `{:require_permission, p}` protege a live session pela permissão e redireciona para `/` sem ela;
    `{:require_permission, p, caminho}` redireciona para `caminho` (o admin usa uma página de "sem
    acesso", para não voltar ao login num loop).
    """

    import Phoenix.Component, only: [assign: 3]

    alias Hidra.Access.{Session, Tenant}

    def on_mount({:load_role, scope}, _params, _session, socket) do
      socket =
        socket
        |> put_user(scope, socket.assigns[:current_user])
        |> Phoenix.LiveView.attach_hook(:hidra_load_role, :handle_event, fn _event,
                                                                            _params,
                                                                            socket ->
          {:cont, put_user(socket, scope, socket.assigns[:current_user])}
        end)

      {:cont, socket}
    end

    def on_mount({:require_permission, permission}, params, session, socket),
      do: on_mount({:require_permission, permission, "/"}, params, session, socket)

    def on_mount({:require_permission, permission, redirect_to}, _params, _session, socket) do
      if Hidra.Access.can?(socket.assigns[:current_user], permission) do
        {:cont, socket}
      else
        {:halt, Phoenix.LiveView.redirect(socket, to: redirect_to)}
      end
    end

    defp put_user(socket, scope, user) do
      user = Session.active_user(user)

      socket
      |> assign(:current_user, user)
      |> assign(
        :current_scope,
        struct(scope, current_user: user, current_tenant: Tenant.of(user))
      )
    end
  end
end
