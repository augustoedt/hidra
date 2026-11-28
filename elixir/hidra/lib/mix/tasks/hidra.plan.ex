if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Plan do
    @shortdoc "Valida ou aplica um plano de geradores"

    @moduledoc """
    Executa um plano: vários geradores do Hidra encomendados num arquivo JSON
    (`docs/spec/09-geradores.md`).

        mix hidra.plan validate plano.json          # confere os passos, sem gerar
        mix hidra.plan apply plano.json --dry-run   # diff de todos os passos
        mix hidra.plan apply plano.json --yes       # aplica; depois roda ash.codegen e hidra.check

    Formato:

        {"steps": [
          {"gen": "resource", "args": ["Invitations.Invitation"], "opts": {"attrs": "email:string:required"}},
          {"gen": "action", "args": ["Invitations.Invitation", "accept"], "opts": {"type": "update", "own": true}}
        ]}

    `validate` imprime uma linha JSON (`{"ok": true, "steps": N}`) ou sai com 1 e a lista de
    problemas, cada um com a correção. `apply` valida antes, para no primeiro passo com problema
    e diz qual foi, e termina com uma linha JSON com os arquivos alterados e o que o agente ainda
    precisa escrever. Como os geradores são idempotentes, o plano corrigido pode ser aplicado de
    novo inteiro. `--no-check` pula o `hidra.check` final.
    """

    use Igniter.Mix.Task

    alias Igniter.Project.Deps

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:file],
        schema: [yes: :boolean, check: :boolean],
        defaults: [check: true],
        aliases: [y: :yes]
      }
    end

    @impl Mix.Task
    def run(["validate", file | _]) do
      case load(file) do
        {:ok, steps} -> Mix.shell().info(Jason.encode!(%{ok: true, steps: length(steps)}))
        {:error, problems} -> fail(problems)
      end
    end

    def run(["apply", file | rest]) do
      case load(file) do
        {:ok, _steps} ->
          Process.delete(__MODULE__)
          super([file | rest])
          report(Process.delete(__MODULE__))

        {:error, problems} ->
          fail(problems)
      end
    end

    def run(_argv),
      do:
        Mix.raise(
          "Use `mix hidra.plan validate <plano.json>` ou `mix hidra.plan apply <plano.json> --yes`."
        )

    defp report(%{failed: problem}), do: fail([problem])
    defp report(%{} = result), do: Mix.shell().info(Jason.encode!(Map.put(result, :ok, true)))
    defp report(nil), do: :ok

    defp fail(problems) do
      Mix.shell().error(Jason.encode!(%{ok: false, problems: problems}))
      exit({:shutdown, 1})
    end

    @doc false
    def load(file) do
      with {:ok, body} <- read(file),
           {:ok, %{"steps" => steps}} when is_list(steps) and steps != [] <- decode(body) do
        problems = steps |> Enum.with_index(1) |> Enum.flat_map(&step_problems/1)

        if problems == [], do: {:ok, steps}, else: {:error, problems}
      else
        {:error, problems} -> {:error, problems}
        _ -> {:error, ["o plano precisa ser {\"steps\": [...]} com ao menos um passo"]}
      end
    end

    defp step_problems({step, index}) do
      case Hidra.Gen.step_argv(step) do
        {:ok, _task, _argv} -> []
        {:error, errors} -> Enum.map(errors, &"passo #{index}: #{&1}")
      end
    end

    defp read(file) do
      case File.read(file) do
        {:ok, body} -> {:ok, body}
        {:error, reason} -> {:error, ["não li #{file}: #{:file.format_error(reason)}"]}
      end
    end

    defp decode(body) do
      case Jason.decode(body) do
        {:ok, plan} -> {:ok, plan}
        {:error, error} -> {:error, ["JSON inválido: #{Exception.message(error)}"]}
      end
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      case load(igniter.args.positional.file) do
        {:ok, steps} -> apply_steps(igniter, steps)
        {:error, problems} -> Enum.reduce(problems, igniter, &Igniter.add_issue(&2, &1))
      end
    end

    defp apply_steps(igniter, steps) do
      steps
      |> Enum.with_index(1)
      |> Enum.reduce_while({igniter, []}, fn {step, index}, {igniter, todo} ->
        {:ok, task, argv} = Hidra.Gen.step_argv(step)
        # `add_issue` insere no começo: os problemas novos são os primeiros.
        before = length(igniter.issues)
        igniter = Igniter.compose_task(igniter, task, argv)

        if length(igniter.issues) > before do
          problem =
            "passo #{index} (#{step["gen"]}) falhou: " <>
              Enum.join(Enum.take(igniter.issues, length(igniter.issues) - before), "; ")

          Process.put(__MODULE__, %{failed: problem})
          {:halt, {Igniter.add_issue(igniter, problem), todo}}
        else
          {:cont, {igniter, todo ++ todo(step)}}
        end
      end)
      |> finish()
    end

    defp finish({igniter, todo}) do
      if Process.get(__MODULE__) do
        igniter
      else
        files =
          igniter.rewrite
          |> Rewrite.sources()
          |> Enum.filter(&Rewrite.Source.updated?/1)
          |> Enum.map(& &1.path)
          |> Enum.sort()

        Process.put(__MODULE__, %{files: files, todo: todo})

        igniter
        |> then(
          &if(Deps.has_dep?(&1, :ash_postgres),
            do: Igniter.add_task(&1, "ash.codegen", ["hidra_plan"]),
            else: &1
          )
        )
        |> then(&if(&1.args.options[:check], do: Igniter.add_task(&1, "hidra.check"), else: &1))
      end
    end

    # O que o gerador deixa para o agente escrever.
    defp todo(%{"gen" => "action", "args" => [resource, name | _]}),
      do: ["escreva o corpo da action :#{name} em #{resource}"]

    defp todo(%{"gen" => "resource", "args" => [resource | _]}),
      do: ["revise atributos e validações de #{resource}"]

    defp todo(_step), do: []
  end
end
