defmodule Mix.Tasks.Hidra.GenTest do
  use ExUnit.Case, async: false

  import Igniter.Test

  alias Mix.Tasks.Hidra.Plan

  @mix_exs """
  defmodule Test.MixProject do
    use Mix.Project

    def project, do: [app: :test, version: "0.1.0", elixir: "~> 1.18", deps: deps()]
    def application, do: [extra_applications: [:logger]]

    defp deps do
      [
        {:ash, "~> 3.0"},
        {:simple_sat, "~> 0.1"}
      ]
    end
  end
  """

  defp project do
    test_project(files: %{"mix.exs" => @mix_exs})
    |> Igniter.compose_task("hidra.install", ["--yes"])
    |> apply_igniter!()
  end

  defp content(igniter, path) do
    {:ok, source} = Rewrite.source(igniter.rewrite, path)
    Rewrite.Source.get(source, :content)
  end

  # Sem espaços nem parênteses: o formatador do projeto de teste põe parênteses e quebra linhas.
  defp compact(igniter, path), do: igniter |> content(path) |> String.replace(~r/[\s()]/, "")

  test "hidra.gen.permission acrescenta ao catálogo uma vez só" do
    igniter =
      project()
      |> Igniter.compose_task("hidra.gen.permission", ["invitations_send", "Enviar convites"])
      |> Igniter.compose_task("hidra.gen.permission", ["invitations_send", "Enviar convites"])

    catalog = content(igniter, "lib/test/access/permission.ex")
    assert catalog =~ ~s(invitations_send: "Enviar convites")
    assert length(String.split(catalog, "invitations_send")) == 2
  end

  test "hidra.gen.domain cria o domain com Hidra.Domain" do
    igniter = Igniter.compose_task(project(), "hidra.gen.domain", ["Invitations"])

    assert content(igniter, "lib/test/invitations.ex") =~ "Hidra.Domain"
  end

  test "hidra.gen.resource gera resource, permissões, interface e teste" do
    igniter =
      Igniter.compose_task(project(), "hidra.gen.resource", [
        "Invitations.Invitation",
        "--attrs",
        "email:string:required,note:string"
      ])

    assert igniter.issues == []

    resource = compact(igniter, "lib/test/invitations/invitation.ex")
    assert resource =~ "useHidra.Resource"
    assert resource =~ "action:read,:invitations_read"
    assert resource =~ "action[:create,:update,:destroy],:invitations_manage"
    assert resource =~ "realm:backoffice"
    assert resource =~ "paginationoffset?:true,required?:false"

    catalog = content(igniter, "lib/test/access/permission.ex")
    assert catalog =~ "invitations_read"
    assert catalog =~ "invitations_manage"

    domain = content(igniter, "lib/test/invitations.ex")

    for name <-
          ~w(list_invitations get_invitation create_invitation update_invitation destroy_invitation),
        do: assert(domain =~ name)

    assert content(igniter, "test/test/invitations/invitation_test.exs") =~ "Ash.Generator"
  end

  test "--label descreve as permissões e dá nome à área na tela de perfis" do
    igniter =
      project()
      |> Igniter.compose_task("hidra.gen.resource", [
        "Invitations.Invitation",
        "--label",
        "convites"
      ])

    assert igniter.issues == []
    catalog = content(igniter, "lib/test/access/permission.ex")
    assert catalog =~ ~s(invitations_read: "Ver convites")
    assert catalog =~ ~s(invitations_manage: "Gerenciar convites")
    assert catalog =~ ~r/@areas\s*\[[^\]]*invitations: "Convites"/

    # Rodar de novo não duplica a área.
    again =
      igniter
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.resource", [
        "Invitations.Invitation",
        "--label",
        "convites"
      ])

    assert length(
             Regex.scan(
               ~r/invitations: "Convites"/,
               content(again, "lib/test/access/permission.ex")
             )
           ) == 1
  end

  test "hidra.gen.action exige a categoria e acrescenta action, linha e define" do
    base =
      project()
      |> Igniter.compose_task("hidra.gen.resource", ["Invitations.Invitation"])
      |> apply_igniter!()

    missing = Igniter.compose_task(base, "hidra.gen.action", ["Invitations.Invitation", "accept"])
    assert [issue] = missing.issues
    assert issue =~ "--permission"

    igniter =
      Igniter.compose_task(base, "hidra.gen.action", [
        "Invitations.Invitation",
        "accept",
        "--type",
        "update",
        "--own"
      ])

    resource = compact(igniter, "lib/test/invitations/invitation.ex")
    assert resource =~ "update:accept"
    assert resource =~ "own[:accept]"
    assert content(igniter, "lib/test/invitations.ex") =~ "accept_invitation"
  end

  test "rodar os geradores de novo não muda nada" do
    igniter =
      project()
      |> Igniter.compose_task("hidra.gen.resource", ["Invitations.Invitation"])
      |> Igniter.compose_task("hidra.gen.action", [
        "Invitations.Invitation",
        "accept",
        "--permission",
        "invitations_manage"
      ])
      |> apply_igniter!()

    igniter
    |> Igniter.compose_task("hidra.gen.resource", ["Invitations.Invitation"])
    |> Igniter.compose_task("hidra.gen.action", [
      "Invitations.Invitation",
      "accept",
      "--permission",
      "invitations_manage"
    ])
    |> assert_unchanged()
  end

  describe "catálogo e plano" do
    @tag :tmp_dir
    test "hidra.gen lista os geradores com flags e pré-condições" do
      names = Enum.map(Hidra.Gen.list(), & &1.name)
      # O admin é do pacote hidra_admin, que este pacote não carrega.
      assert names == ~w(domain resource action integration permission audit attachment)

      {:ok, action} = Hidra.Gen.fetch("action")
      assert %{args: [%{name: :resource}, %{name: :name}]} = action
      assert Enum.any?(action.flags, &(&1.name == "--own" and &1.type == :boolean))
      assert Jason.encode!(%{generators: Hidra.Gen.list()})
    end

    @tag :tmp_dir
    test "validate aponta cada problema com o passo e a correção", %{tmp_dir: dir} do
      file = Path.join(dir, "plano.json")

      File.write!(
        file,
        Jason.encode!(%{
          steps: [
            %{gen: "resouce", args: ["X"]},
            %{gen: "action", args: ["Invitations.Invitation"]},
            %{gen: "action", args: ["A", "b"], opts: %{tipo: "update", own: "sim"}}
          ]
        })
      )

      assert {:error, problems} = Plan.load(file)
      assert Enum.any?(problems, &(&1 =~ "passo 1: gerador \"resouce\" não existe"))
      assert Enum.any?(problems, &(&1 =~ "passo 2: action recebe os argumentos [resource name]"))
      assert Enum.any?(problems, &(&1 =~ "passo 3: action não tem a opção \"tipo\""))
      assert Enum.any?(problems, &(&1 =~ "opção own de action é boolean"))
    end

    @tag :tmp_dir
    test "apply roda os passos em ordem e para no que falha", %{tmp_dir: dir} do
      good = Path.join(dir, "bom.json")
      bad = Path.join(dir, "ruim.json")

      File.write!(
        good,
        Jason.encode!(%{
          steps: [
            %{gen: "resource", args: ["Invitations.Invitation"], opts: %{attrs: "email:string"}},
            %{
              gen: "action",
              args: ["Invitations.Invitation", "accept"],
              opts: %{type: "update", own: true}
            }
          ]
        })
      )

      File.write!(
        bad,
        Jason.encode!(%{
          steps: [%{gen: "action", args: ["Nada.Aqui", "x"], opts: %{public: true}}]
        })
      )

      igniter = Igniter.compose_task(project(), "hidra.plan", [good, "--no-check"])
      assert igniter.issues == []
      assert compact(igniter, "lib/test/invitations/invitation.ex") =~ "own[:accept]"

      failed = Igniter.compose_task(project(), "hidra.plan", [bad])

      assert Enum.any?(
               failed.issues,
               &(&1 =~ "passo 1 (action) falhou: Test.Nada.Aqui não existe")
             )
    end
  end

  describe "hidra.gen.audit" do
    @audit_mix String.replace(
                 @mix_exs,
                 ~s({:simple_sat, "~> 0.1"}),
                 ~s({:simple_sat, "~> 0.1"}, {:ash_paper_trail, "~> 0.8"})
               )

    defp audit_project do
      test_project(files: %{"mix.exs" => @audit_mix})
      |> Igniter.compose_task("hidra.install", ["--yes"])
      |> Igniter.compose_task("hidra.gen.resource", [
        "Invitations.Invitation",
        "--attrs",
        "email:string"
      ])
      |> apply_igniter!()
    end

    test "liga o AshPaperTrail no resource e no domain e gera o teste" do
      igniter =
        Igniter.compose_task(audit_project(), "hidra.gen.audit", ["Invitations.Invitation"])

      assert igniter.issues == []

      resource = compact(igniter, "lib/test/invitations/invitation.ex")
      assert resource =~ "AshPaperTrail.Resource"
      assert resource =~ "change_tracking_mode:changes_only"
      assert resource =~ "sensitive_attributes:redact"
      assert resource =~ "apply_can_read_policy?true"
      assert resource =~ "belongs_to_actor:user,Test.Accounts.User,domain:Test.Accounts"

      domain = compact(igniter, "lib/test/invitations.ex")
      assert domain =~ "AshPaperTrail.Domain"
      assert domain =~ "include_versions?true"

      assert_creates(igniter, "test/test/invitations/invitation_audit_test.exs")
    end

    test "rodar de novo não muda nada" do
      audit_project()
      |> Igniter.compose_task("hidra.gen.audit", ["Invitations.Invitation"])
      |> apply_igniter!()
      |> Igniter.compose_task("hidra.gen.audit", ["Invitations.Invitation"])
      |> assert_unchanged()
    end

    test "sem ash_paper_trail, diz o que instalar" do
      igniter = Igniter.compose_task(project(), "hidra.gen.audit", ["Invitations.Invitation"])
      assert [issue] = igniter.issues
      assert issue =~ "mix igniter.install ash_paper_trail"
    end
  end

  describe "sem o módulo rbac (--with accounts)" do
    defp accounts_project do
      test_project(files: %{"mix.exs" => @mix_exs})
      |> Igniter.compose_task("hidra.install", ["--with", "accounts", "--yes"])
      |> apply_igniter!()
    end

    test "hidra.gen.resource gera policy Ash comum e teste por ator, sem permissões" do
      igniter =
        Igniter.compose_task(accounts_project(), "hidra.gen.resource", [
          "Notes.Note",
          "--attrs",
          "body:string"
        ])

      assert igniter.issues == []

      resource = compact(igniter, "lib/test/notes/note.ex")
      assert resource =~ "useAsh.Resource"
      assert resource =~ "Ash.Policy.Authorizer"
      assert resource =~ "authorize_ifactor_present"
      refute resource =~ "permissionsdo"
      refute resource =~ "Hidra.Resource"

      assert content(igniter, "test/test/notes/note_test.exs") =~ "sem ator não cria"

      refute Enum.any?(
               Rewrite.sources(igniter.rewrite),
               &(&1.path == "lib/test/access/permission.ex")
             )
    end

    test "hidra.gen.action: sem flag segue a policy; --permission explica que é do rbac" do
      base =
        accounts_project()
        |> Igniter.compose_task("hidra.gen.resource", ["Notes.Note"])
        |> apply_igniter!()

      ok = Igniter.compose_task(base, "hidra.gen.action", ["Notes.Note", "archive"])
      assert ok.issues == []
      assert compact(ok, "lib/test/notes/note.ex") =~ "update:archive"

      denied =
        Igniter.compose_task(base, "hidra.gen.action", [
          "Notes.Note",
          "archive",
          "--permission",
          "notes_manage"
        ])

      assert [issue] = denied.issues
      assert issue =~ "módulo rbac"
    end
  end
end
