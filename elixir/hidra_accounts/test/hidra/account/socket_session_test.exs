defmodule Hidra.Account.SocketSessionTest do
  use ExUnit.Case, async: true

  import ExUnit.CaptureLog

  alias Hidra.Account.SocketSession

  defmodule OkEndpoint do
    @moduledoc false
    def broadcast(topic, event, payload) do
      send(self(), {:broadcast, topic, event, payload})
      :ok
    end
  end

  defmodule DownEndpoint do
    @moduledoc false
    def broadcast(topic, _event, _payload), do: {:error, {:dispatch_failed, topic}}
  end

  defmodule RaisingEndpoint do
    @moduledoc false
    def broadcast(_topic, _event, _payload), do: raise(ArgumentError, "unknown registry: X")
  end

  defmodule ExitingEndpoint do
    @moduledoc false
    def broadcast(_topic, _event, _payload), do: exit(:noproc)
  end

  test "id do socket é o tópico da sessão; sem sessão, nil" do
    assert SocketSession.topic("abc") == "socket_session:abc"
    assert SocketSession.id(%{assigns: %{hidra_session: %{jti: "abc"}}}) == "socket_session:abc"
    assert SocketSession.id(%{assigns: %{}}) == nil
  end

  test "disconnect manda disconnect no tópico da sessão" do
    assert :ok = SocketSession.disconnect(OkEndpoint, "abc")
    assert_received {:broadcast, "socket_session:abc", "disconnect", %{}}
  end

  test "erro do PubSub vira aviso fixo no log, sem o motivo (que traz o tópico com o jti)" do
    log =
      capture_log(fn -> assert :ok = SocketSession.disconnect(DownEndpoint, "jti-secreto") end)

    assert log =~ "não foi fechado na hora"
    refute log =~ "jti-secreto"
    refute log =~ "dispatch_failed"
  end

  test "exceção ou saída do PubSub não interrompe o logout" do
    for endpoint <- [RaisingEndpoint, ExitingEndpoint] do
      log = capture_log(fn -> assert :ok = SocketSession.disconnect(endpoint, "jti-secreto") end)

      assert log =~ "não foi fechado na hora"
      refute log =~ "jti-secreto"
      refute log =~ "unknown registry"
    end
  end
end
