defmodule Hidra.Dsl.AccountTest do
  use ExUnit.Case, async: true

  alias Ash.Resource.Info, as: ResourceInfo
  alias Hidra.Fixtures.Rbac.{BackofficeProfile, Role, User}

  @system Hidra.Access.system_actor()

  # ETS privado por processo: cada teste cria os próprios papéis.
  setup do
    member =
      role!(%{key: :member, realm: :backoffice, permissions: [:users_read], built_in?: true})

    manager =
      role!(%{key: :manager, realm: :backoffice, permissions: [:users_read, :users_manage]})

    client = role!(%{key: :product, realm: :product, permissions: []})
    %{member: member, manager: manager, client: client}
  end

  # Papel do sistema (`built_in?`) só pela action `seed`, como o seed gerado.
  defp role!(attrs) do
    action = if attrs[:built_in?], do: :seed, else: :create
    Role |> Ash.Changeset.for_create(action, attrs, actor: @system) |> Ash.create!()
  end

  defp actor(permissions), do: %{id: Ash.UUID.generate(), role: %{permissions: permissions}}

  defp user!(attrs, actor \\ @system) do
    User |> Ash.Changeset.for_create(:create, attrs, actor: actor) |> Ash.create!()
  end

  defp assign(user, role, actor) do
    user
    |> Ash.Changeset.for_update(:assign_role, %{role_id: role.id}, actor: actor)
    |> Ash.update()
  end

  describe "transformer" do
    test "acrescenta realm, papel, perfis, cálculo profile e assign_role" do
      assert %{constraints: constraints} = ResourceInfo.attribute(User, :realm)
      assert constraints[:one_of] == [:backoffice, :product]
      assert %{destination: Role} = ResourceInfo.relationship(User, :role)

      assert %{destination: BackofficeProfile} =
               ResourceInfo.relationship(User, :backoffice_profile)

      assert ResourceInfo.calculation(User, :profile)
      assert %{type: :update} = ResourceInfo.action(User, :assign_role)
    end
  end

  describe "criação" do
    test "dá o papel padrão do realm", %{member: member} do
      user = user!(%{email: "a@x.com", realm: :backoffice})
      assert user.role_id == member.id
    end

    test "cria o perfil do realm junto e o cálculo profile o devolve" do
      user = user!(%{email: "b@x.com", realm: :backoffice, profile: %{department: "TI"}})
      user = Ash.load!(user, :profile, actor: @system)

      assert %Ash.Union{type: :backoffice, value: %BackofficeProfile{department: "TI"}} =
               user.profile
    end

    test "sem o papel padrão no banco, explica o que fazer" do
      error =
        assert_raise Ash.Error.Invalid, fn ->
          user!(%{email: "c@x.com", realm: :product})
        end

      assert Exception.message(error) =~ "rode o seed dos papéis"
    end
  end

  describe "assign_role" do
    test "quem tem as permissões do papel atribui", %{manager: manager} do
      user = user!(%{email: "d@x.com", realm: :backoffice})
      assert {:ok, user} = assign(user, manager, actor([:users_read, :users_manage]))
      assert user.role_id == manager.id
    end

    test "não atribui papel com permissão que quem atribui não tem", %{manager: manager} do
      user = user!(%{email: "e@x.com", realm: :backoffice})

      # tem users_manage para chamar a action, mas não users_read, que o papel concede
      assert {:error, error} = assign(user, manager, actor([:users_manage]))
      assert Exception.message(error) =~ "não tem as permissões users_read"
    end

    test "não atribui papel de outro realm", %{client: client} do
      user = user!(%{email: "f@x.com", realm: :backoffice})
      assert {:error, error} = assign(user, client, actor([:internal_owner]))
      assert Exception.message(error) =~ "é do realm product, e a conta é do realm backoffice"
    end

    test "quem tem permissão reservada atribui qualquer papel do realm", %{manager: manager} do
      user = user!(%{email: "g@x.com", realm: :backoffice})
      assert {:ok, _} = assign(user, manager, actor([:internal_owner]))
    end
  end

  describe "own (o próprio ator)" do
    test "o usuário edita o próprio registro sem users_manage, e não o de outro" do
      ana = user!(%{email: "ana@x.com", realm: :backoffice})
      bia = user!(%{email: "bia@x.com", realm: :backoffice})
      ana_actor = Map.put(ana, :role, %{permissions: []})

      assert {:ok, %{email: "ana2@x.com"}} =
               ana
               |> Ash.Changeset.for_update(:update, %{email: "ana2@x.com"}, actor: ana_actor)
               |> Ash.update()

      assert {:error, %Ash.Error.Forbidden{}} =
               bia
               |> Ash.Changeset.for_update(:update, %{email: "x@x.com"}, actor: ana_actor)
               |> Ash.update()
    end

    test "permissão ou próprio ator: quem tem users_manage edita qualquer um" do
      bia = user!(%{email: "bia2@x.com", realm: :backoffice})

      assert {:ok, _} =
               bia
               |> Ash.Changeset.for_update(:update, %{email: "y@x.com"},
                 actor: actor([:users_manage])
               )
               |> Ash.update()
    end

    test "conta suspensa não age nem sobre o próprio registro" do
      ana = user!(%{email: "ana3@x.com", realm: :backoffice})
      suspended = ana |> Map.put(:status, :suspended) |> Map.put(:role, %{permissions: []})

      assert {:error, %Ash.Error.Forbidden{}} =
               ana
               |> Ash.Changeset.for_update(:update, %{email: "z@x.com"}, actor: suspended)
               |> Ash.update()
    end

    test "via :user, o dono lê só o próprio perfil" do
      ana = user!(%{email: "ana4@x.com", realm: :backoffice, profile: %{department: "A"}})
      _bia = user!(%{email: "bia4@x.com", realm: :backoffice, profile: %{department: "B"}})
      ana_actor = Map.put(ana, :role, %{permissions: []})

      assert {:ok, [%BackofficeProfile{department: "A"}]} =
               Ash.read(BackofficeProfile, actor: ana_actor)
    end
  end

  describe "conta suspensa" do
    test "perde todo acesso, inclusive o de permissão reservada", %{manager: manager} do
      suspended = %{
        id: Ash.UUID.generate(),
        status: :suspended,
        role: %{permissions: [:internal_owner, :users_manage]}
      }

      refute Hidra.Access.can?(suspended, :users_manage)
      refute Hidra.Access.can?(suspended, :internal_owner)

      user = user!(%{email: "s@x.com", realm: :backoffice})
      assert {:error, %Ash.Error.Forbidden{} = error} = assign(user, manager, suspended)
      assert Exception.message(error) =~ "conta suspended: sem acesso"
    end

    test "o User nasce ativo" do
      assert user!(%{email: "t@x.com", realm: :backoffice}).status == :active
    end
  end

  describe "load_role e can?" do
    test "carrega o papel e can? passa a responder pelo papel", %{manager: manager} do
      user = user!(%{email: "h@x.com", realm: :backoffice})
      {:ok, user} = assign(user, manager, @system)

      {:ok, user} = Hidra.Access.load_role(user)
      assert Hidra.Access.can?(user, :users_manage)
      refute Hidra.Access.can?(user, :roles_manage)
    end
  end

  describe "RoleNotInUse" do
    test "papel atribuído a uma conta não é excluído; sem contas, é", %{manager: manager} do
      user = user!(%{email: "r@x.com", realm: :backoffice})
      {:ok, _} = assign(user, manager, @system)

      assert {:error, error} = Ash.destroy(manager, actor: @system)
      assert Exception.message(error) =~ "papel em uso"

      spare = role!(%{key: :spare, realm: :backoffice, permissions: []})
      assert :ok = Ash.destroy(spare, actor: @system)
    end

    test "papel do sistema não é excluído", %{member: member} do
      assert {:error, error} = Ash.destroy(member, actor: @system)
      assert Exception.message(error) =~ "papel do sistema não pode ser excluído"
    end
  end

  describe "NoEscalation na edição de papéis" do
    test "permissão reservada não vai para papel editável" do
      assert {:error, error} =
               Role
               |> Ash.Changeset.for_create(
                 :create,
                 %{key: :x, realm: :backoffice, permissions: [:internal_owner]},
                 actor: @system
               )
               |> Ash.create()

      assert Exception.message(error) =~ "permissão reservada não vai para papel editável"
    end

    test "gestor de papéis não cria papel do sistema: built_in? só pelo seed" do
      assert {:error, error} =
               Role
               |> Ash.Changeset.for_create(
                 :create,
                 %{key: :fixo, realm: :backoffice, permissions: [], built_in?: true},
                 actor: actor([:roles_manage])
               )
               |> Ash.create()

      assert Exception.message(error) =~ "built_in?"

      assert {:error, %Ash.Error.Forbidden{}} =
               Role
               |> Ash.Changeset.for_create(
                 :seed,
                 %{key: :fixo, realm: :backoffice, built_in?: true},
                 actor: actor([:roles_manage])
               )
               |> Ash.create()
    end

    test "quem edita não concede permissão que não tem", %{member: member} do
      assert {:error, error} =
               member
               |> Ash.Changeset.for_update(
                 :update,
                 %{permissions: [:roles_manage, :users_manage]},
                 actor: actor([:roles_manage])
               )
               |> Ash.update()

      assert Exception.message(error) =~ "quem edita não tem as permissões users_manage"
    end
  end
end
