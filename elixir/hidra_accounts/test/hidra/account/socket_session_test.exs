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
    def broadcast(_topic, _event, _payload), do: {:error, :pubsub_down}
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

  test "falha do PubSub vira aviso no log, sem o jti" do
    log =
      capture_log(fn -> assert :ok = SocketSession.disconnect(DownEndpoint, "jti-secreto") end)

    assert log =~ "não foi fechado na hora"
    assert log =~ ":pubsub_down"
    refute log =~ "jti-secreto"
  end
end
