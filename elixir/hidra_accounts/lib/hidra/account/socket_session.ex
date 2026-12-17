if Code.ensure_loaded?(Plug.Conn) and Code.ensure_loaded?(AshAuthentication.Plug.Helpers) do
  defmodule Hidra.Account.SocketSession do
    @moduledoc """
    Sessão de um socket autenticado pelo token do login (o mesmo do `Authorization: Bearer`).

    O `connect` de um `Phoenix.Socket` roda uma vez; um Channel vive por horas. Validar o token só
    na conexão deixaria o socket agindo depois do logout, do vencimento do token, da suspensão da
    conta ou da troca de papel. Aqui:

      * `connect/4` valida o token como o HTTP (`Hidra.Account.Token.user/2`) e guarda no socket
        só a identificação da sessão (`jti`, `sub`, vencimento), nunca o JWT;
      * `revalidate/1`, no início de cada `handle_in`, confere o vencimento, o token ainda guardado
        e não revogado (pelo `jti`, no token resource do AshAuthentication) e relê a conta pelo
        `get_by_subject`, como o HTTP faz a cada requisição. Devolve o socket com `ash_actor` e
        `ash_tenant` atuais, ou `:error`: o Channel encerra e o cliente refaz o login.

    Logout: `sign_out/2` revoga os tokens do `Authorization: Bearer` e derruba na hora os sockets
    abertos com eles. O `id/1` do socket é `"socket_session:<jti>"`, e o endpoint fecha toda
    conexão com esse id ao receber `"disconnect"` (`Phoenix.Socket`, "Disconnecting").

    Opções de `connect/4`:

      * `:load` - função que recebe a conta lida e devolve a conta a usar ou `nil` (com o rbac,
        `&Hidra.Access.Session.active_user/1`: papel carregado, suspensa recusada). Padrão: a
        própria conta;
      * `:tenant` - função que recebe a conta e devolve o tenant (com o rbac,
        `&Hidra.Access.Tenant.of/1`). Padrão: `tenant_id` da conta, se houver.
    """

    require Logger

    alias AshAuthentication.{Info, Jwt}
    alias AshAuthentication.Plug.Helpers
    alias AshAuthentication.TokenResource.Actions
    alias Hidra.Account.Token

    @assign :hidra_session

    @typedoc "O que fica no socket: identifica a sessão sem guardar o token."
    @type t :: %{
            otp_app: atom(),
            resource: module(),
            subject: String.t(),
            jti: String.t(),
            exp: integer() | nil,
            load: (struct() -> struct() | nil),
            tenant: (struct() -> term())
          }

    @doc """
    Autentica o socket pelo token. `{:ok, socket}` com `ash_actor`, `ash_tenant` e a sessão
    atribuídos; `:error` para token inválido, vencido, revogado ou conta recusada por `:load`.
    """
    @spec connect(socket, atom(), term(), keyword()) :: {:ok, socket} | :error
          when socket: %{assigns: map()}
    def connect(socket, otp_app, token, opts \\ []) do
      load = Keyword.get(opts, :load, & &1)
      tenant = Keyword.get(opts, :tenant, &Map.get(&1, :tenant_id))

      with {:ok, user} <- Token.user(otp_app, token),
           %{} = user <- load.(user),
           {:ok, %{"sub" => subject, "jti" => jti} = claims} <- Jwt.peek(token) do
        session = %{
          otp_app: otp_app,
          resource: user.__struct__,
          subject: subject,
          jti: jti,
          exp: claims["exp"],
          load: load,
          tenant: tenant
        }

        {:ok, put(socket, user, session)}
      else
        _ -> :error
      end
    end

    @doc """
    Confere a sessão do socket antes de um comando. `{:ok, socket}` com a conta e o tenant relidos;
    `:error` se o token venceu ou foi revogado, ou se a conta sumiu ou foi recusada por `:load`.

    Socket sem sessão e sem ator (projeto sem login) passa como está; socket com ator mas sem
    sessão é recusado (o ator não veio de `connect/4`).
    """
    @spec revalidate(socket) :: {:ok, socket} | :error when socket: %{assigns: map()}
    def revalidate(%{assigns: assigns} = socket) do
      case Map.get(assigns, @assign) do
        nil ->
          if Map.get(assigns, :ash_actor) == nil, do: {:ok, socket}, else: :error

        session ->
          with true <- unexpired?(session),
               true <- token_valid?(session),
               {:ok, user} <-
                 AshAuthentication.subject_to_user(session.subject, session.resource),
               %{} = user <- session.load.(user) do
            {:ok, put(socket, user, session)}
          else
            _ -> :error
          end
      end
    end

    @doc """
    Id do socket para o `id/1` do `Phoenix.Socket`: `"socket_session:<jti>"` com sessão, `nil` sem
    (socket sem login não pode ser derrubado por sessão).
    """
    @spec id(%{assigns: map()}) :: String.t() | nil
    def id(socket) do
      case session(socket) do
        %{jti: jti} -> topic(jti)
        nil -> nil
      end
    end

    @doc "Tópico (e id de socket) da sessão de um `jti`."
    @spec topic(String.t()) :: String.t()
    def topic(jti) when is_binary(jti), do: "socket_session:" <> jti

    @doc """
    Logout do `DELETE /api/session`: revoga os tokens do `Authorization: Bearer` (como
    `AshAuthentication.Plug.Helpers.revoke_bearer_tokens/2`) e derruba os sockets abertos com eles.

    Só derruba a sessão de um token com assinatura válida e ainda não revogado, conferido antes de
    revogar: um token forjado com o `jti` de outra pessoa não fecha o socket dela.
    """
    @spec sign_out(Plug.Conn.t(), atom()) :: Plug.Conn.t()
    def sign_out(conn, otp_app) do
      jtis = verified_jtis(conn, otp_app)

      # `tenant: nil` de propósito: o token do login é global (o login não sabe o tenant, ADR 0022),
      # mas o `Hidra.Access.Plug` põe o tenant da conta no conn, e o helper usaria esse tenant para
      # verificar o token, que seria recusado sem revogar. O tenant do conn não muda.
      conn = Helpers.revoke_bearer_tokens(conn, otp_app, tenant: nil)

      case conn.private[:phoenix_endpoint] do
        nil -> :ok
        endpoint -> Enum.each(jtis, &disconnect(endpoint, &1))
      end

      conn
    end

    @doc """
    Fecha os sockets abertos com a sessão do `jti` (broadcast de `"disconnect"` no tópico da
    sessão). Sempre devolve `:ok`: falha do PubSub (`{:error, _}`, exceção ou saída do processo)
    vira um aviso fixo no log, sem o motivo (que pode trazer o tópico, com o `jti`). A revogação
    já feita continua valendo, e o próximo comando do socket é recusado por `revalidate/1`.
    """
    @spec disconnect(module(), String.t()) :: :ok
    def disconnect(endpoint, jti) do
      result =
        try do
          endpoint.broadcast(topic(jti), "disconnect", %{})
        rescue
          _exception -> {:error, :exception}
        catch
          :exit, _reason -> {:error, :exit}
        end

      case result do
        :ok ->
          :ok

        {:error, category} ->
          Logger.warning(
            "Hidra: a sessão foi revogada, mas o socket não foi fechado na hora " <>
              "(falha do PubSub: #{category(category)})."
          )

          :ok
      end
    end

    defp category(:exception), do: "exceção"
    defp category(:exit), do: "processo indisponível"
    defp category(_reason), do: "erro"

    defp verified_jtis(conn, otp_app) do
      conn
      |> Plug.Conn.get_req_header("authorization")
      |> Enum.flat_map(fn
        "Bearer " <> token ->
          case Jwt.verify(token, otp_app) do
            {:ok, %{"jti" => jti}, _resource} -> [jti]
            _ -> []
          end

        _other ->
          []
      end)
    end

    @doc "A sessão guardada no socket (sem o token), ou `nil`."
    @spec session(%{assigns: map()}) :: t() | nil
    def session(%{assigns: assigns}), do: Map.get(assigns, @assign)

    defp put(socket, user, session) do
      assigns =
        Map.merge(socket.assigns, %{
          :ash_actor => user,
          :ash_tenant => session.tenant.(user),
          @assign => session
        })

      %{socket | assigns: assigns}
    end

    defp unexpired?(%{exp: nil}), do: true
    defp unexpired?(%{exp: exp}), do: System.system_time(:second) < exp

    # Como o HTTP (`retrieve_from_bearer`): com `require_token_presence_for_authentication?`, o
    # token precisa estar guardado (o logout o apaga); sem, basta não estar revogado.
    defp token_valid?(%{resource: resource, jti: jti}) do
      case Info.authentication_tokens_token_resource(resource) do
        {:ok, token_resource} ->
          if Info.authentication_tokens_require_token_presence_for_authentication?(resource) do
            match?(
              {:ok, [_token]},
              Actions.get_token(token_resource, %{"jti" => jti, "purpose" => "user"})
            )
          else
            not Actions.jti_revoked?(token_resource, jti)
          end

        _ ->
          false
      end
    end
  end
end
