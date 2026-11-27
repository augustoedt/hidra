defmodule Hidra.Integration.HidraCheckTest do
  @moduledoc """
  Gera um projeto Mix de verdade que depende do Hidra por path, planta uma violação de cada
  regra e roda `mix hidra.check` e `mix hidra.hook` como o agente rodaria.

      mix test --include integration
  """

  use ExUnit.Case, async: false

  @moduletag :integration
  @moduletag :tmp_dir
  @moduletag timeout: 300_000

  @hidra Path.expand("../..", __DIR__)

  setup %{tmp_dir: tmp_dir} do
    write(tmp_dir, "mix.exs", """
    defmodule Demo.MixProject do
      use Mix.Project

      def project do
        [app: :demo, version: "0.1.0", elixir: "~> 1.18", deps: [{:hidra, path: #{inspect(@hidra)}}]]
      end
    end
    """)

    write(
      tmp_dir,
      ".formatter.exs",
      ~s|[inputs: ["{mix,.formatter}.exs", "{lib,test}/**/*.{ex,exs}"]]\n|
    )

    write(
      tmp_dir,
      ".credo.exs",
      ~s|%{configs: [%{name: "default", plugins: [{Hidra.Credo, []}]}]}\n|
    )

    write(tmp_dir, "test/test_helper.exs", "ExUnit.start()\n")

    write(tmp_dir, "lib/demo.ex", """
    defmodule Demo do
      @moduledoc "Demo."
    end
    """)

    # O Ash chega pela dependência do hidra; os módulos abaixo só existem para as violações
    # plantadas compilarem.
    write(tmp_dir, "lib/demo/stubs.ex", """
    defmodule Demo.User do
      @moduledoc false
    end

    defmodule Demo.Accounts do
      @moduledoc false
      def get_user!(id, _opts), do: id
    end
    """)

    {_out, 0} = mix(tmp_dir, ["deps.get"])
    {_out, 0} = mix(tmp_dir, ["format"])
    %{root: tmp_dir}
  end

  test "projeto limpo passa e sai com 0", %{root: root} do
    {out, status} = mix(root, ["hidra.check", "--format", "json"])
    assert status == 0, out
    assert %{"status" => "passed", "findings" => []} = json(out)
  end

  test "acha as violações com as quatro partes e sai com 1", %{root: root} do
    write(root, "lib/demo_web/user_live.ex", """
    defmodule DemoWeb.UserLive do
      @moduledoc "Tela."

      def users(actor), do: Ash.read!(Demo.User, actor: actor)
      def user(id), do: Demo.Accounts.get_user!(id, authorize?: false)
    end
    """)

    {out, status} = mix(root, ["hidra.check", "--format", "json"])
    assert status == 1, out

    rules =
      json(out)["findings"] |> Enum.map(&{&1["rule"], &1["file"], &1["line"]}) |> Enum.sort()

    assert rules == [
             {"ash/no-ash-in-web", "lib/demo_web/user_live.ex", 4},
             {"ash/no-authorize-false-in-web", "lib/demo_web/user_live.ex", 5}
           ]

    for finding <- json(out)["findings"] do
      assert finding["fix"] != "" and finding["doc"] =~ "mix hidra.explain"
    end
  end

  test "disable-for-this-file sem ADR não esconde o achado", %{root: root} do
    write(root, "lib/demo_web/x.ex", """
    # credo:disable-for-this-file
    defmodule DemoWeb.X do
      @moduledoc "X."
      def x(r), do: Ash.read!(r)
    end
    """)

    {out, 1} = mix(root, ["hidra.check", "--format", "json"])
    assert [%{"rule" => "docs/no-silent-disable", "line" => 1}] = json(out)["findings"]
  end

  test "hook devolve 2 e a mensagem no stderr para o arquivo editado", %{root: root} do
    file =
      write(root, "lib/demo_web/y.ex", """
      defmodule DemoWeb.Y do
        @moduledoc "Y."
        def y(id), do: Demo.Accounts.get_user!(id, authorize?: false)
      end
      """)

    event = JSON.encode!(%{"tool_name" => "Edit", "tool_input" => %{"file_path" => file}})
    input = Path.join(root, "event.json")
    File.write!(input, event)

    {out, status} =
      System.cmd("sh", ["-c", "mix hidra.hook claude < event.json"],
        cd: root,
        stderr_to_stdout: true
      )

    assert status == 2
    assert out =~ "[ash/no-authorize-false-in-web] lib/demo_web/y.ex:3"
    assert out =~ "Como corrigir:"
  end

  test "roda com stdin fechado sem travar", %{root: root} do
    {out, status} =
      System.cmd("sh", ["-c", "mix hidra.check --format json < /dev/null"], cd: root)

    assert status == 0, out
  end

  defp write(root, path, content) do
    full = Path.join(root, path)
    File.mkdir_p!(Path.dirname(full))
    File.write!(full, content)
    full
  end

  defp mix(root, args),
    do: System.cmd("mix", args, cd: root, stderr_to_stdout: true, env: [{"MIX_ENV", "dev"}])

  defp json(out) do
    [line] =
      out |> String.split("\n") |> Enum.filter(&String.starts_with?(&1, "{\"")) |> Enum.take(-1)

    JSON.decode!(line)
  end
end
