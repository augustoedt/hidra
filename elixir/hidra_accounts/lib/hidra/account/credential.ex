if Code.ensure_loaded?(Plug.Conn) and Code.ensure_loaded?(AshAuthentication.Plug.Helpers) do
  defmodule Hidra.Account.Credential do
    @moduledoc """
    Confere se uma sessão de login ainda vale, separando "não vale" de "não deu para conferir"
    (erro ou exceção ao ler o token ou a conta, como banco fora). Usado pelo socket
    (`Hidra.Account.SocketSession`) e pelo `GET /api/session` gerado (`bearer_unavailable?/2`).

    `unavailable?/2` classifica um token que o AshAuthentication recusou: lê o `jti` e o `sub` sem
    verificar a assinatura e consulta o token e a conta só para saber se as consultas falham. Nunca
    concede acesso: no pior caso, um token forjado vira "indisponível" em vez de "inválido", e só
    enquanto o banco estiver fora. O AshAuthentication trata erro na consulta de revogação como
    token revogado, e por isso a classificação precisa refazer as consultas.
    """

    alias AshAuthentication.{Info, Jwt}
    alias AshAuthentication.TokenResource.Actions

    @type reason :: :session_expired | :session_unavailable

    @doc "O token do `jti` ainda vale (guardado, ou não revogado sem presença obrigatória)."
    @spec token(module(), String.t()) :: :ok | {:error, reason()}
    def token(resource, jti) do
      case Info.authentication_tokens_token_resource(resource) do
        {:ok, token_resource} ->
          if Info.authentication_tokens_require_token_presence_for_authentication?(resource),
            do: stored(Actions.get_token(token_resource, %{"jti" => jti, "purpose" => "user"})),
            else: not_revoked(token_resource, jti)

        _ ->
          {:error, :session_expired}
      end
    end

    @doc "A conta do `sub` (pelo `get_by_subject`, que já recusa conta suspensa)."
    @spec account(String.t(), module()) :: {:ok, struct()} | {:error, reason()}
    def account(subject, resource) do
      case AshAuthentication.subject_to_user(subject, resource) do
        {:ok, user} -> {:ok, user}
        {:error, %Ash.Error.Query.NotFound{}} -> {:error, :session_expired}
        {:error, _error} -> {:error, :session_unavailable}
      end
    end

    @doc """
    `true` quando um token recusado pelo AshAuthentication foi recusado porque o token ou a conta
    não puderam ser lidos (e não porque não valem). Ver o moduledoc.
    """
    @spec unavailable?(atom(), String.t()) :: boolean()
    def unavailable?(otp_app, token) do
      with {:ok, %{"jti" => jti, "sub" => subject}} <- Jwt.peek(token),
           {:ok, resource} <- resource(otp_app, subject),
           :ok <- token(resource, jti),
           {:ok, _user} <- account(subject, resource) do
        false
      else
        {:error, :session_unavailable} -> true
        _ -> false
      end
    rescue
      _exception -> true
    catch
      :exit, _reason -> true
    end

    @doc """
    `true` quando algum token do `Authorization: Bearer` da requisição foi recusado por não poder
    ser lido (ver `unavailable?/2`). Para o `GET /api/session` responder 503 em vez de 401, seja o
    pipeline o `load_from_bearer` do AshAuthentication.Phoenix ou o `Hidra.Account.Plug.Bearer`.
    """
    @spec bearer_unavailable?(Plug.Conn.t(), atom()) :: boolean()
    def bearer_unavailable?(conn, otp_app) do
      conn
      |> Plug.Conn.get_req_header("authorization")
      |> Enum.any?(fn
        "Bearer " <> token -> unavailable?(otp_app, token)
        _other -> false
      end)
    end

    defp resource(otp_app, subject) do
      name = URI.parse(subject).path

      otp_app
      |> AshAuthentication.authenticated_resources()
      |> Enum.find(&(to_string(Info.authentication_subject_name!(&1)) == name))
      |> case do
        nil -> :error
        resource -> {:ok, resource}
      end
    end

    defp stored({:ok, [_token]}), do: :ok
    defp stored({:ok, _none}), do: {:error, :session_expired}
    defp stored({:error, _error}), do: {:error, :session_unavailable}

    defp not_revoked(token_resource, jti),
      do: if(Actions.jti_revoked?(token_resource, jti), do: {:error, :session_expired}, else: :ok)
  end
end
