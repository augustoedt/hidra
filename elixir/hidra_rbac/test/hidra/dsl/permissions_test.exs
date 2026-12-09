defmodule Hidra.Dsl.PermissionsTest do
  use ExUnit.Case, async: true

  require Spark.Test

  alias Hidra.Dsl.Permissions.Info
  alias Hidra.Fixtures.Rbac.User

  # ETS privado por processo: cada teste semeia o papel padrão das contas.
  setup do
    Hidra.Fixtures.Rbac.Role
    |> Ash.Changeset.for_create(:seed, %{key: :member, realm: :backoffice, built_in?: true},
      actor: Hidra.Access.system_actor()
    )
    |> Ash.create!()

    :ok
  end

  defp actor(permissions), do: %{id: Ash.UUID.generate(), role: %{permissions: permissions}}

  defp create(actor, email) do
    User
    |> Ash.Changeset.for_create(:create, %{email: email, realm: :backoffice}, actor: actor)
    |> Ash.create()
  end

  describe "transformer" do
    test "gera uma policy por linha do bloco" do
      descriptions = User |> Ash.Policy.Info.policies() |> Enum.map(& &1.description)

      assert "hidra: permissão users_read" in descriptions
      assert "hidra: permissão users_manage" in descriptions
      assert "hidra: pública" in descriptions
    end

    test "o bypass das permissões reservadas vem antes das outras policies" do
      [first | _] = Ash.Policy.Info.policies(User)
      assert first.bypass?
      assert first.description == "hidra: permissões reservadas"
    end

    test "as geradas entram depois do último bypass escrito no resource e antes das outras escritas" do
      descriptions =
        Hidra.Fixtures.Rbac.Trusted
        |> Ash.Policy.Info.policies()
        |> Enum.map(&{&1.bypass?, &1.description})

      assert [{true, "hidra: permissões reservadas"}, {true, _written} | rest] = descriptions
      assert List.last(rest) == {nil, "escrita: depois das geradas"}
      assert {nil, "hidra: permissão users_read"} in rest
    end

    test "Info diz a permissão de cada action" do
      assert Info.permission_for(User, :read) == :users_read
      assert Info.permission_for(User, :update) == :users_manage
      assert Info.permission_for(User, :lookup_by_email) == :public
      assert Info.permissions_realm!(User) == :backoffice
    end
  end

  describe "em execução" do
    test "o bypass escrito no resource vale antes das geradas (leitura sem ator do login)" do
      alias Hidra.Fixtures.Rbac.Trusted

      Trusted
      |> Ash.Changeset.for_create(:create, %{name: "a"}, actor: actor([:users_manage]))
      |> Ash.create!()

      trusted = Trusted |> Ash.Query.set_context(%{trusted?: true}) |> Ash.read!(actor: nil)
      assert [%{name: "a"}] = trusted
      assert {:ok, []} = Ash.read(Trusted, actor: nil)
    end

    test "escrita sem a permissão é negada; com ela, passa" do
      assert {:error, %Ash.Error.Forbidden{}} = create(actor([:users_read]), "a@x.com")
      assert {:ok, _user} = create(actor([:users_manage]), "b@x.com")
    end

    test "a negação diz qual permissão faltou" do
      {:error, error} = create(actor([:users_read]), "e@x.com")
      assert Exception.message(error) =~ "requer a permissão users_manage"
    end

    test "permissão reservada passa sem a permissão da action" do
      assert {:ok, _} = create(actor([:internal_owner]), "owner@x.com")
      assert {:ok, _} = create(Hidra.Access.system_actor(), "system@x.com")
    end

    test "ator sem papel carregado não passa" do
      assert {:error, %Ash.Error.Forbidden{}} = create(%{id: "x", role: nil}, "c@x.com")
    end

    test "leitura sem a permissão devolve lista vazia" do
      {:ok, _} = create(actor([:users_manage]), "d@x.com")

      assert {:ok, []} = Ash.read(User, actor: actor([]))
      assert {:ok, [_ | _]} = Ash.read(User, actor: actor([:users_read]))
    end

    test "action internal: sem policy gerada, nega ator comum e passa pelo ator de sistema" do
      {:ok, _} = create(actor([:users_manage]), "i@x.com")

      assert {:ok, []} = Ash.read(User, action: :get_by_subject, actor: actor([:users_read]))

      assert {:ok, [_ | _]} =
               Ash.read(User, action: :get_by_subject, actor: Hidra.Access.system_actor())

      assert Info.permission_for(User, :get_by_subject) == :internal
    end

    test "action pública passa sem ator" do
      assert {:ok, _} = Ash.read(User, action: :lookup_by_email, actor: nil)
    end
  end

  describe "verifiers" do
    test "action sem permissão e action inexistente no bloco" do
      errors =
        Spark.Test.dsl_errors do
          defmodule Missing do
            @moduledoc false
            use Ash.Resource,
              data_layer: Ash.DataLayer.Ets,
              authorizers: [Ash.Policy.Authorizer],
              extensions: [Hidra.Dsl.Permissions]

            attributes do
              uuid_primary_key(:id)
            end

            actions do
              defaults([:read, :create])
            end

            permissions do
              realm(:backoffice)
              action([:read, :archive], :users_read)
            end
          end
        end

      messages = messages(errors)

      assert Enum.any?(
               messages,
               &(&1 =~ "[rbac/every-action-covered]" and
                   &1 =~ "sem permissão nem `public`: :create")
             )

      assert Enum.any?(messages, &(&1 =~ "cita action que não existe: :archive"))
    end

    test "permissão fora do catálogo, realm desconhecido, sem authorizer e checagem de papel" do
      errors =
        Spark.Test.dsl_errors do
          defmodule Wrong do
            @moduledoc false
            use Ash.Resource,
              data_layer: Ash.DataLayer.Ets,
              extensions: [Hidra.Dsl.Permissions]

            attributes do
              uuid_primary_key(:id)
            end

            actions do
              defaults([:read])
            end

            permissions do
              realm(:staff)
              action(:read, :user_read)
            end
          end

          defmodule RoleCheck do
            @moduledoc false
            use Ash.Resource,
              data_layer: Ash.DataLayer.Ets,
              authorizers: [Ash.Policy.Authorizer],
              extensions: [Hidra.Dsl.Permissions]

            attributes do
              uuid_primary_key(:id)
            end

            actions do
              defaults([:read, :update])
            end

            permissions do
              realm(:backoffice)
              action([:read, :update], :users_manage)
            end

            policies do
              policy action(:update) do
                authorize_if(actor_attribute_equals(:role, :admin))
              end

              policy action(:read) do
                authorize_if(expr(^actor(:role) == :admin))
              end
            end
          end
        end

      messages = messages(errors)
      assert Enum.any?(messages, &(&1 =~ "[rbac/known-permission] :user_read não está em"))
      assert Enum.any?(messages, &(&1 =~ "[rbac/realm-matches] o realm :staff"))
      assert Enum.any?(messages, &(&1 =~ "[rbac/authorizer-present]"))
      assert Enum.count(messages, &(&1 =~ "[rbac/no-role-check]")) == 2
    end

    test "no-role-check cobre os atributos de papel configurados, como admin?" do
      errors =
        Spark.Test.dsl_errors do
          defmodule AdminFlag do
            @moduledoc false
            use Ash.Resource,
              data_layer: Ash.DataLayer.Ets,
              authorizers: [Ash.Policy.Authorizer],
              extensions: [Hidra.Dsl.Permissions]

            attributes do
              uuid_primary_key(:id)
            end

            actions do
              defaults([:read])
            end

            permissions do
              realm(:backoffice)
              action(:read, :users_read)
            end

            policies do
              policy action(:read) do
                authorize_if(actor_attribute_equals(:admin?, true))
              end
            end
          end
        end

      assert Enum.any?(messages(errors), &(&1 =~ "[rbac/no-role-check]"))
    end
  end

  defp messages(errors), do: for({_module, errs} <- errors, e <- errs, do: e.message)
end
