defmodule Hidra.Credo.ChannelActorTest do
  @moduledoc """
  Regras `ash/no-system-actor-in-web` e `ash/actor-from-session`, com os casos de um Channel: o
  comando que delega ao domain com o ator do socket e o snapshot lido com esse ator passam; o ator
  montado do payload e o ator de sistema são acusados. Contornar o Ash por `Repo`, `Ash.*` ou
  `authorize?: false` já é coberto (Boundary, `ash/no-ash-in-web`, `ash/no-authorize-false-in-web`).
  """

  use Credo.Test.Case

  alias Hidra.Credo.Check.{ActorFromSession, NoSystemActorInWeb}

  @channel "lib/meu_app_web/channels/pedido_channel.ex"

  @valid """
  defmodule MeuAppWeb.PedidoChannel do
    use Phoenix.Channel

    def handle_in("criar", params, socket) do
      MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.current_user)
      {:reply, :ok, socket}
    end

    def handle_in("cancelar", _params, socket) do
      MeuApp.Pedidos.cancelar_pedido(scope: socket.assigns.current_scope)
      {:noreply, socket}
    end

    def handle_info(:snapshot, socket) do
      pedidos = MeuApp.Pedidos.listar_pedidos!(actor: socket.assigns.current_user)
      push(socket, "snapshot", %{pedidos: pedidos})
      {:noreply, socket}
    end

    def anonimo, do: MeuApp.Pedidos.catalogo(actor: nil)
    def de_variavel(user), do: MeuApp.Pedidos.catalogo(actor: user)
  end
  """

  test "comando pelo domain com o ator do socket e snapshot do servidor passam nas duas regras" do
    for check <- [ActorFromSession, NoSystemActorInWeb] do
      @valid |> to_source_file(@channel) |> run_check(check) |> refute_issues()
    end
  end

  describe "ash/actor-from-session" do
    test "acusa o ator montado do payload ou de um mapa escrito na hora" do
      """
      defmodule MeuAppWeb.PedidoChannel do
        def handle_in("a", params, socket), do: MeuApp.Pedidos.criar_pedido(params, actor: %{id: params["user_id"]})
        def handle_in("b", payload, socket), do: MeuApp.Pedidos.criar_pedido(%{}, actor: payload["user"])
        def handle_in("c", _params, socket), do: MeuApp.Pedidos.criar_pedido(%{}, actor: %MeuApp.Accounts.User{id: 1})
      end
      """
      |> to_source_file(@channel)
      |> run_check(ActorFromSession)
      |> assert_issues(fn issues ->
        assert Enum.map(issues, & &1.line_no) == [2, 3, 4]
        assert hd(issues).message =~ "[ash/actor-from-session]"
      end)
    end

    test "acusa o ator do payload passado por Keyword.put e put_new; o da sessão passa" do
      """
      defmodule MeuAppWeb.PedidoChannel do
        def a(opts, payload), do: MeuApp.Pedidos.listar(Keyword.put(opts, :actor, payload["user"]))
        def b(opts, params), do: MeuApp.Pedidos.listar(Keyword.put_new(opts, :actor, %{id: params["id"]}))
        def c(opts, socket), do: MeuApp.Pedidos.listar(Keyword.put(opts, :actor, socket.assigns.current_user))
      end
      """
      |> to_source_file(@channel)
      |> run_check(ActorFromSession)
      |> assert_issues(fn issues -> assert Enum.map(issues, & &1.line_no) == [2, 3] end)
    end

    test "fora da web não se aplica" do
      """
      defmodule MeuApp.Pedidos.Importar do
        def run(params), do: MeuApp.Pedidos.criar_pedido(params, actor: %{id: params["id"]})
      end
      """
      |> to_source_file("lib/meu_app/pedidos/importar.ex")
      |> run_check(ActorFromSession)
      |> refute_issues()
    end
  end

  describe "ash/no-system-actor-in-web" do
    test "acusa o ator de sistema na web, pelo nome completo ou por alias" do
      """
      defmodule MeuAppWeb.PedidoChannel do
        alias Hidra.Access

        def a(socket), do: push(socket, "s", MeuApp.Pedidos.listar_pedidos!(actor: Hidra.Access.system_actor()))
        def b, do: MeuApp.Pedidos.listar_pedidos!(actor: Access.system_actor())
        def c, do: MeuApp.Pedidos.listar_pedidos!(actor: Hidra.Actor.system())
      end
      """
      |> to_source_file(@channel)
      |> run_check(NoSystemActorInWeb)
      |> assert_issues(fn issues ->
        assert Enum.map(issues, & &1.line_no) == [4, 5, 6]
        assert hd(issues).message =~ "[ash/no-system-actor-in-web]"
      end)
    end

    test "resolve alias com as: e alias múltiplo; módulo de mesmo nome fora do Hidra passa" do
      """
      defmodule MeuAppWeb.PedidoChannel do
        alias Hidra.Access, as: Auth
        alias Hidra.{Actor}

        def a, do: MeuApp.Pedidos.listar!(actor: Auth.system_actor())
        def b, do: MeuApp.Pedidos.listar!(actor: Actor.system())
        def c, do: MeuApp.Actor.system()
        def d, do: MeuApp.Access.system_actor()
      end
      """
      |> to_source_file(@channel)
      |> run_check(NoSystemActorInWeb)
      |> assert_issues(fn issues -> assert Enum.map(issues, & &1.line_no) == [5, 6] end)
    end

    test "fora da web (seed, job) o ator de sistema continua permitido" do
      """
      defmodule MeuApp.Access.Seeds do
        def run, do: MeuApp.Access.criar_papeis(actor: Hidra.Access.system_actor())
      end
      """
      |> to_source_file("lib/meu_app/access/seeds.ex")
      |> run_check(NoSystemActorInWeb)
      |> refute_issues()
    end
  end
end
