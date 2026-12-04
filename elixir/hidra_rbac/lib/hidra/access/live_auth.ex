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

    `{:load_role, scope}` carrega o papel no mount e relê a conta (status e papel) a cada
    `handle_event`: a revogação de uma permissão e a suspensão valem no próximo evento. Conta
    suspensa no mount fica sem usuário; suspensa com a tela aberta, a tela é interrompida e vai
    para `/`.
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
          refresh(socket, scope)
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

    @doc """
    O que o gancho faz a cada evento: relê a conta. Conta que tinha sessão e foi suspensa (ou
    sumiu) interrompe a tela e vai para `/`.
    """
    def refresh(socket, scope) do
      case {socket.assigns[:current_user], Session.reload_active(socket.assigns[:current_user])} do
        {%{}, nil} -> {:halt, Phoenix.LiveView.redirect(socket, to: "/")}
        {_before, user} -> {:cont, assign_user(socket, scope, user)}
      end
    end

    defp put_user(socket, scope, user), do: assign_user(socket, scope, Session.active_user(user))

    defp assign_user(socket, scope, user) do
      socket
      |> assign(:current_user, user)
      |> assign(
        :current_scope,
        struct(scope, current_user: user, current_tenant: Tenant.of(user))
      )
    end
  end
end
