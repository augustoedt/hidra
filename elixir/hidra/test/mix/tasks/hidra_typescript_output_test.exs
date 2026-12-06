defmodule Mix.Tasks.Hidra.Typescript.OutputTest do
  # Troca o diretório da VM (File.cd!): não roda em paralelo.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias Mix.Tasks.Hidra.Typescript.Output

  @moduletag :tmp_dir

  setup %{tmp_dir: dir} do
    File.mkdir_p!(Path.join(dir, "config"))

    File.write!(Path.join(dir, "config/config.exs"), """
    import Config

    config :ash_typescript,
      output_file: "priv/typescript/ash_rpc.ts",
      run_endpoint: "/rpc/run"
    """)

    previous = File.cwd!()
    File.cd!(dir)
    on_exit(fn -> File.cd!(previous) end)
    Mix.shell(Mix.Shell.Process)
    on_exit(fn -> Mix.shell(Mix.Shell.IO) end)
    :ok
  end

  defp last_json do
    assert_received {:mix_shell, :info, [line]}
    JSON.decode!(line)
  end

  test "sem argumento, mostra o destino atual" do
    Output.run([])

    assert %{"ok" => true, "output_file" => "priv/typescript/ash_rpc.ts", "changed" => false} =
             last_json()
  end

  test "uma pasta vira <pasta>/ash_rpc.ts e só o output_file muda" do
    Output.run(["../meu-app/src/lib/ash"])

    assert %{"output_file" => "../meu-app/src/lib/ash/ash_rpc.ts", "changed" => true} =
             last_json()

    config = File.read!("config/config.exs")
    assert config =~ ~s(output_file: "../meu-app/src/lib/ash/ash_rpc.ts")
    assert config =~ ~s(run_endpoint: "/rpc/run")

    Output.run(["../meu-app/src/lib/ash/ash_rpc.ts"])
    assert %{"changed" => false} = last_json()
  end

  test "sem a config do ash_typescript, diz como instalar" do
    File.write!("config/config.exs", "import Config\n")

    assert_raise Mix.Error, ~r/hidra.typescript.install/, fn ->
      capture_io(fn -> Output.run([]) end)
    end
  end
end
