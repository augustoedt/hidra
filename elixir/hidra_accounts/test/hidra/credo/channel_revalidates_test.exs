defmodule Hidra.Credo.Check.ChannelRevalidatesTest do
  use Credo.Test.Case

  alias Hidra.Credo.Check.ChannelRevalidates

  @channel "lib/meu_app_web/channels/pedido_channel.ex"

  defp run(source, file \\ @channel),
    do: source |> to_source_file(file) |> run_check(ChannelRevalidates)

  test "o RpcChannel gerado (revalida no handle_in) passa" do
    """
    defmodule MeuAppWeb.RpcChannel do
      use Phoenix.Channel
      alias Hidra.Account.SocketSession

      def join("rpc:" <> _topic, _payload, socket), do: {:ok, socket}

      def handle_in(event, params, socket) when event in ["run", "validate"] do
        case SocketSession.revalidate(socket) do
          {:ok, socket} -> {:reply, {:ok, params}, socket}
          :error -> {:stop, {:shutdown, :session_expired}, {:error, %{reason: "session_expired"}}, socket}
        end
      end
    end
    """
    |> run()
    |> refute_issues()
  end

  test "acusa handle_in que não confere a sessão" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use MeuAppWeb, :channel

      def handle_in("criar", params, socket),
        do: {:reply, MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.ash_actor), socket}

      def handle_in("cancelar", _params, socket) do
        {:noreply, socket}
      end
    end
    """
    |> run()
    |> assert_issues(fn issues ->
      assert Enum.map(issues, & &1.line_no) == [4, 7]
      assert hd(issues).message =~ "[accounts/channel-revalidates]"
    end)
  end

  test "aceita a conferência por função do próprio módulo, em mais de um nível, e pelo nome completo" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel

      def handle_in("criar", params, socket), do: with_session(socket, &criar(&1, params))
      def handle_in("listar", _params, socket), do: checked(socket)

      defp with_session(socket, fun) do
        case Hidra.Account.SocketSession.revalidate(socket) do
          {:ok, socket} -> fun.(socket)
          :error -> {:stop, {:shutdown, :session_expired}, socket}
        end
      end

      defp checked(socket), do: with_session(socket, &{:reply, :ok, &1})
      defp criar(socket, _params), do: {:reply, :ok, socket}
    end
    """
    |> run()
    |> refute_issues()
  end

  test "revalidate de outro módulo com o mesmo nome não conta" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias MeuApp.SocketSession

      def handle_in("criar", _params, socket) do
        {:ok, socket} = SocketSession.revalidate(socket)
        {:reply, :ok, socket}
      end
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 5 end)
  end

  test "função de mesmo nome com outra aridade não conta" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias Hidra.Account.SocketSession

      def handle_in(_event, params, socket), do: dispatch(params, socket)

      defp dispatch(_params, socket), do: {:noreply, socket}
      def dispatch(socket), do: SocketSession.revalidate(socket)
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 5 end)
  end

  test "função em que só uma cláusula revalida não conta" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias Hidra.Account.SocketSession

      def handle_in(event, _params, socket), do: dispatch(event, socket)

      defp dispatch("criar", socket), do: SocketSession.revalidate(socket)
      defp dispatch(_other, socket), do: {:noreply, socket}
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 5 end)
  end

  test "handle_in com rescue é analisado (sem revalidar, acusa; revalidando, passa)" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias Hidra.Account.SocketSession

      def handle_in("criar", params, socket) do
        MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.ash_actor)
        {:noreply, socket}
      rescue
        ArgumentError -> {:stop, :shutdown, socket}
      end

      def handle_in("listar", _params, socket) do
        {:ok, socket} = SocketSession.revalidate(socket)
        {:noreply, socket}
      rescue
        MatchError -> {:stop, :shutdown, socket}
      end
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 5 end)
  end

  test "função de outro módulo do mesmo arquivo não conta" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel

      def handle_in(_event, _params, socket), do: dispatch(socket)

      defp dispatch(socket), do: {:noreply, socket}
    end

    defmodule MeuAppWeb.OutroModulo do
      def dispatch(socket), do: Hidra.Account.SocketSession.revalidate(socket)
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 4 end)
  end

  test "alias declarado dentro de outra função não vale no handle_in" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias MeuApp.SocketSession

      def handle_in(_event, _params, socket) do
        {:ok, socket} = SocketSession.revalidate(socket)
        {:noreply, socket}
      end

      def outra do
        alias Hidra.Account.SocketSession
        SocketSession
      end
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 5 end)
  end

  test "alias declarado na própria função vale" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel

      def handle_in(_event, _params, socket) do
        alias Hidra.Account.SocketSession
        {:ok, socket} = SocketSession.revalidate(socket)
        {:noreply, socket}
      end
    end
    """
    |> run()
    |> refute_issues()
  end

  test "revalidação por pipe, direto e por função do módulo, passa" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias Hidra.Account.SocketSession

      def handle_in("criar", _params, socket) do
        case socket |> SocketSession.revalidate() do
          {:ok, socket} -> {:noreply, socket}
          :error -> {:stop, :shutdown, socket}
        end
      end

      def handle_in("listar", _params, socket), do: socket |> checked(:listar)

      defp checked(socket, _event), do: SocketSession.revalidate(socket)
    end
    """
    |> run()
    |> refute_issues()
  end

  test "com o módulo accounts desligado, a regra não se aplica" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      def handle_in(_event, _params, socket), do: {:noreply, socket}
    end
    """
    |> to_source_file(@channel)
    |> run_check(ChannelRevalidates, modules: [:core])
    |> refute_issues()
  end

  test "alias declarado depois não vale para a função escrita antes" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel

      alias MeuApp.SocketSession

      def handle_in(_event, _params, socket), do: SocketSession.revalidate(socket)

      alias Hidra.Account.SocketSession

      def outra(socket), do: SocketSession.revalidate(socket)
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 6 end)
  end

  test "módulo interno herda só os aliases declarados antes dele" do
    """
    defmodule MeuAppWeb.Canais do
      alias MeuApp.SocketSession

      defmodule PedidoChannel do
        use Phoenix.Channel
        def handle_in(_event, _params, socket), do: SocketSession.revalidate(socket)
      end

      alias Hidra.Account.SocketSession
    end
    """
    |> run()
    |> assert_issue(fn issue -> assert issue.line_no == 6 end)
  end

  test "alias encadeado resolve pelo alias anterior" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel
      alias Hidra.Account
      alias Account.SocketSession

      def handle_in(_event, _params, socket), do: SocketSession.revalidate(socket)
    end
    """
    |> run()
    |> refute_issues()
  end

  test "função com argumento de valor padrão conta nas duas aridades" do
    """
    defmodule MeuAppWeb.PedidoChannel do
      use Phoenix.Channel

      def handle_in(_event, _params, socket), do: with_session(socket)

      defp with_session(socket, _opts \\\\ []),
        do: Hidra.Account.SocketSession.revalidate(socket)
    end
    """
    |> run()
    |> refute_issues()
  end

  test "não se aplica fora de Channel nem fora da web" do
    """
    defmodule MeuAppWeb.UserSocket do
      use Phoenix.Socket
      def handle_in(_a, _b, socket), do: {:noreply, socket}
    end
    """
    |> run("lib/meu_app_web/user_socket.ex")
    |> refute_issues()

    """
    defmodule MeuApp.Pedidos.Canal do
      use Phoenix.Channel
      def handle_in(_a, _b, socket), do: {:noreply, socket}
    end
    """
    |> run("lib/meu_app/pedidos/canal.ex")
    |> refute_issues()
  end
end
