defmodule Hidra.Integration.HidraAdminTest do
  @moduledoc """
  Cria um projeto Phoenix 1.8 com Ash e AshAuthentication.Phoenix (`mix igniter.new`), instala o
  Hidra e roda os testes gerados: o admin LiveView (login, saída sem acesso e painel) e os de acesso.

      mix test --include integration

  Precisa dos archives `igniter_new` e `phx_new`. Sem Postgres: `User` e `Token` passam para ETS só
  para o teste.
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag timeout: 1_800_000

  @elixir Path.expand("../../..", __DIR__)
  @hidra Path.join(@elixir, "hidra")
  @tmp Path.expand("../../tmp", __DIR__)
  @root Path.join(@tmp, "integration_admin")

  setup_all do
    File.rm_rf!(@root)
    File.mkdir_p!(@tmp)

    {out, 0} =
      System.cmd(
        "mix",
        [
          "igniter.new",
          "integration_admin",
          "--with",
          "phx.new",
          "--with-args=--no-ecto --no-mailer --no-dashboard --no-gettext",
          "--install",
          "ash,ash_phoenix,ash_authentication,ash_authentication_phoenix",
          "--auth-strategy",
          "password",
          "--yes"
        ],
        cd: @tmp,
        stderr_to_stdout: true
      )

    mix_exs = Path.join(@root, "mix.exs")

    File.write!(
      mix_exs,
      String.replace(
        File.read!(mix_exs),
        "defp deps do\n    [\n",
        "defp deps do\n    [\n      {:hidra, path: #{inspect(@hidra)}},\n      {:hidra_accounts, path: #{inspect(Path.join(@elixir, "hidra_accounts"))}},\n      {:hidra_rbac, path: #{inspect(Path.join(@elixir, "hidra_rbac"))}},\n      {:hidra_admin, path: #{inspect(Path.join(@elixir, "hidra_admin"))}},\n",
        global: false
      )
    )

    {_out, 0} = mix(["deps.get"])
    {install, status} = mix(["hidra.install", "--yes"])

    for file <-
          ~w(lib/integration_admin/accounts/user.ex lib/integration_admin/accounts/token.ex),
        do: use_ets(file)

    %{new_out: out, install_out: install, install_status: status}
  end

  test "o hidra.install gera o admin e o projeto compila sem achado do Hidra",
       %{install_out: out, install_status: status} do
    assert status == 0, out
    assert File.exists?(Path.join(@root, "lib/integration_admin_web/admin/components.ex"))
    assert File.read!(Path.join(@root, "lib/integration_admin_web/router.ex")) =~ ":hidra_admin"
    assert File.read!(Path.join(@root, "lib/integration_admin.ex")) =~ "use Boundary"

    {out, 0} = mix(["compile"])
    refute out =~ "[rbac/", out
    refute out =~ "[api/", out
    refute out =~ "forbidden reference", out
  end

  test "os testes gerados (admin e acesso) passam no projeto" do
    {out, status} =
      System.cmd("mix", ["test"], cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", "test"}])

    assert status == 0, out
    assert out =~ "0 failures"

    {out, 0} =
      System.cmd("mix", ["test", "test/integration_admin_web/admin"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    # A ordem dos testes é aleatória: as telas de outro teste podem já estar nesta pasta.
    assert out =~ ~r/\d+ tests, 0 failures/
  end

  test "hidra.gen.admin e hidra.gen.audit: telas, histórico e os testes gerados passam" do
    {out, 0} =
      mix([
        "hidra.gen.resource",
        "Invitations.Invitation",
        "--attrs",
        "email:string:required,note:string",
        "--yes"
      ])

    refute out =~ "issue", out

    {out, 0} = mix(["igniter.install", "ash_paper_trail", "--yes"])
    refute out =~ "Issues", out
    {out, 0} = mix(["hidra.gen.audit", "Invitations.Invitation", "--yes"])
    refute out =~ "Issues", out

    use_ets("lib/integration_admin/invitations/invitation.ex")
    {_out, 0} = mix(["compile"])

    {out, 0} =
      mix([
        "hidra.gen.admin",
        "Invitations.Invitation",
        "--nav",
        "Convites",
        "--labels",
        "note:Nota",
        "--yes"
      ])

    refute out =~ "Issues", out

    {out, 0} = mix(["compile"])
    refute out =~ "[rbac/", out

    {out, status} =
      System.cmd("mix", ["test", "test/integration_admin_web/admin/invitation_live_test.exs"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    assert status == 0, out
    assert out =~ "3 tests, 0 failures"

    show = File.read!(Path.join(@root, "lib/integration_admin_web/admin/invitation_live/show.ex"))
    assert show =~ "paper_trail_versions"

    {out, status} =
      System.cmd("mix", ["test", "test/integration_admin/invitations/invitation_audit_test.exs"],
        cd: @root,
        stderr_to_stdout: true,
        env: [{"MIX_ENV", "test"}]
      )

    assert status == 0, out
    assert out =~ "1 test, 0 failures"

    before = snapshot()

    {_out, 0} =
      mix([
        "hidra.gen.admin",
        "Invitations.Invitation",
        "--nav",
        "Convites",
        "--labels",
        "note:Nota",
        "--yes"
      ])

    assert snapshot() == before
  end

  test "rodar o instalador de novo não muda o código" do
    before = snapshot()
    {_out, 0} = mix(["hidra.install", "--yes"])
    assert snapshot() == before
  end

  defp use_ets(path) do
    full = Path.join(@root, path)
    source = File.read!(full)

    unless source =~ "Ash.DataLayer.Ets" do
      File.write!(
        full,
        Regex.replace(
          ~r/use (Ash|Hidra)\.Resource,\n/,
          source,
          "use \\1.Resource,\n    data_layer: Ash.DataLayer.Ets,\n",
          global: false
        )
      )
    end
  end

  defp snapshot do
    (Path.wildcard(Path.join(@root, "{lib,config,test}/**/*.{ex,exs}")) ++
       Path.wildcard(Path.join(@root, "assets/css/*.css")))
    |> Enum.reject(&String.ends_with?(&1, ["user.ex", "token.ex"]))
    |> Map.new(&{&1, File.read!(&1)})
  end

  defp mix(args),
    do: System.cmd("mix", args, cd: @root, stderr_to_stdout: true, env: [{"MIX_ENV", "dev"}])
end
