defmodule Hidra.DomainTest do
  use ExUnit.Case, async: true

  alias Hidra.Domain.Verifiers
  alias Hidra.Fixtures.Api.{Bad, Good}

  defp errors(verifier, domain) do
    case verifier.verify(domain.spark_dsl_config()) do
      :ok -> []
      {:error, errors} -> errors
    end
  end

  defp messages(verifier, domain), do: Enum.map(errors(verifier, domain), & &1.message)

  @verifiers [
    Verifiers.RoutesInDomain,
    Verifiers.IndexPaginated,
    Verifiers.NoAggregatesInBulkRoutes,
    Verifiers.AuthorizerRequired,
    Verifiers.PrimaryReadPlain,
    Verifiers.ExplicitPublicFields,
    Verifiers.NoAuthorizeFalseDefault,
    Verifiers.ResourceAuthorized
  ]

  test "a extensão registra os seis verifiers" do
    assert @verifiers -- Hidra.Domain.verifiers() == []
  end

  test "o domain correto passa em todos os verifiers" do
    for verifier <- @verifiers do
      assert errors(verifier, Good) == [], "#{inspect(verifier)} acusou o domain correto"
    end
  end

  describe "api/routes-in-domain" do
    test "acusa rota declarada no resource" do
      assert [message] = messages(Verifiers.RoutesInDomain, Bad)
      assert message =~ "[api/routes-in-domain] Hidra.Fixtures.Api.Bad.Role declara 1 rota(s)"
      assert message =~ "Como corrigir:"
      assert message =~ "Ver: mix hidra.explain api/routes-in-domain"
    end
  end

  describe "api/index-paginated" do
    test "acusa index sobre read sem pagination" do
      assert [message] = messages(Verifiers.IndexPaginated, Bad)
      assert message =~ "[api/index-paginated] Hidra.Fixtures.Api.Bad.Role, rota index :list"
    end
  end

  describe "api/no-aggregates-in-bulk-routes" do
    test "acusa patch e delete que herdam aggregates dos default_fields do resource" do
      messages = messages(Verifiers.NoAggregatesInBulkRoutes, Bad)
      assert length(messages) == 2

      assert Enum.any?(
               messages,
               &(&1 =~ "rota patch :update devolve os aggregates :user_count")
             )

      assert Enum.any?(messages, &(&1 =~ "rota delete :destroy"))
    end
  end

  describe "api/authorizer-required" do
    test "acusa resource exposto sem Ash.Policy.Authorizer" do
      assert [message] = messages(Verifiers.AuthorizerRequired, Bad)
      assert message =~ "Bad.Role está exposto na API e não usa Ash.Policy.Authorizer"
    end
  end

  describe "api/primary-read-plain" do
    test "acusa read primário com preparation mesmo com o aviso do Ash desligado" do
      messages = messages(Verifiers.PrimaryReadPlain, Bad)

      assert Enum.any?(
               messages,
               &(&1 =~ "o read primário :read de Hidra.Fixtures.Api.Bad.Role tem preparation")
             )
    end

    test "acusa preparation global, que também vale para o read primário" do
      messages = messages(Verifiers.PrimaryReadPlain, Bad)
      assert Enum.any?(messages, &(&1 =~ "Bad.Session tem preparation global"))
    end
  end

  describe "api/no-authorize-false-default" do
    test "acusa define com authorize?: false em default_options" do
      assert [message] = messages(Verifiers.NoAuthorizeFalseDefault, Bad)

      assert message =~
               "o define :get_role de Hidra.Fixtures.Api.Bad.Role tem `authorize?: false`"

      assert message =~ "system_actor"
    end
  end

  describe "rbac/resource-authorized" do
    test "acusa resource do domain sem authorizer" do
      messages = messages(Verifiers.ResourceAuthorized, Bad)

      assert Enum.any?(
               messages,
               &(&1 =~ "Hidra.Fixtures.Api.Bad.Session não usa Ash.Policy.Authorizer")
             )

      assert Enum.all?(messages, &(&1 =~ "use Hidra.Resource"))
    end
  end

  describe "api/explicit-public-fields" do
    test "acusa atributo público com nome ou sufixo de segredo" do
      messages = messages(Verifiers.ExplicitPublicFields, Bad)
      assert Enum.any?(messages, &(&1 =~ "Bad.User.hashed_password é público"))
      assert Enum.any?(messages, &(&1 =~ "Bad.User.invite_token é público"))
      assert length(messages) == 2
    end

    test "nomes extras vêm de config :hidra, :secret_fields" do
      Application.put_env(:hidra, :secret_fields, [:email])
      on_exit(fn -> Application.delete_env(:hidra, :secret_fields) end)

      assert Enum.any?(
               messages(Verifiers.ExplicitPublicFields, Good),
               &(&1 =~ "Good.User.email é público")
             )
    end
  end

  test "os erros trazem a localização da entidade no fonte" do
    [error] = errors(Verifiers.IndexPaginated, Bad)
    assert error.location != nil
  end
end
