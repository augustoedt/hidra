defmodule Hidra.Gen do
  @moduledoc """
  Catálogo dos geradores do Hidra, para o modelo escolher sem abrir código
  (`mix hidra.gen --list --format json`) e para o `mix hidra.plan` validar um plano.

  Argumentos e flags vêm do `info/2` de cada task (a mesma fonte que o Igniter usa para ler a linha
  de comando); a descrição vem do `@shortdoc`.
  """

  @doc """
  Geradores com argumentos e flags, em mapas prontos para JSON. Com a lista de módulos ligados
  (`Hidra.Modules.enabled/1`), só os geradores desses módulos; sem ela, os de todos os carregados.
  """
  @spec list([atom()] | nil) :: [map()]
  def list(enabled \\ nil), do: Enum.map(available(enabled), &describe/1)

  # Geradores dos módulos carregados (`Hidra.Module.generators/0`), cujas tasks existem (os
  # geradores são tasks do Igniter, dependência opcional).

  # Os geradores são tasks do Igniter (dependência opcional): sem ele, a lista fica vazia.
  defp available(enabled) do
    Hidra.Modules.loaded()
    |> Enum.filter(&(is_nil(enabled) or &1.name() in enabled))
    |> Enum.flat_map(&if(function_exported?(&1, :generators, 0), do: &1.generators(), else: []))
    |> Enum.filter(&Code.ensure_loaded?(&1.task))
  end

  @doc "Gerador pelo nome curto (`\"resource\"`)."
  @spec fetch(String.t(), [atom()] | nil) :: {:ok, map()} | :error
  def fetch(name, enabled \\ nil) do
    case Enum.find(available(enabled), &(&1.name == name)) do
      nil -> :error
      gen -> {:ok, describe(gen)}
    end
  end

  defp describe(%{task: task} = gen) do
    info = task.info([], nil)

    %{
      name: gen.name,
      task: Mix.Task.task_name(task),
      description: Mix.Task.shortdoc(task),
      args: Enum.map(info.positional, &arg/1),
      flags:
        for(
          {key, type} <- info.schema,
          key != :yes,
          do: %{name: "--" <> String.replace(to_string(key), "_", "-"), key: key, type: type}
        ),
      requires: gen.requires,
      generates: gen.generates
    }
  end

  defp arg({name, opts}), do: %{name: name, required: !opts[:optional]}
  defp arg(name), do: %{name: name, required: true}

  @doc """
  Confere um passo do plano (`%{"gen" => ..., "args" => [...], "opts" => %{...}}`) e devolve o
  argv da task, ou a lista de problemas, cada um com a correção.
  """
  @spec step_argv(map()) :: {:ok, String.t(), [String.t()]} | {:error, [String.t()]}
  def step_argv(step) when is_map(step) do
    with {:ok, gen} <- gen(step["gen"]),
         {:ok, args} <- args(gen, step["args"] || []),
         {:ok, flags} <- flags(gen, step["opts"] || %{}) do
      {:ok, gen.task, args ++ flags}
    end
  end

  def step_argv(_step),
    do: {:error, ["o passo precisa ser um objeto com \"gen\", \"args\" e \"opts\""]}

  # O plano roda no projeto: só valem os geradores dos módulos ligados nele.
  defp gen(name) do
    enabled = Hidra.Modules.enabled(File.cwd!())

    case fetch(to_string(name), enabled) do
      {:ok, gen} ->
        {:ok, gen}

      :error ->
        names = Enum.map_join(available(enabled), ", ", & &1.name)

        {:error,
         ["gerador #{inspect(name)} não existe. Use um de: #{names} (mix hidra.gen --list)"]}
    end
  end

  defp args(gen, args) when is_list(args) do
    required = Enum.count(gen.args, & &1.required)
    names = Enum.map_join(gen.args, " ", &to_string(&1.name))

    if length(args) in required..length(gen.args)//1 and Enum.all?(args, &is_binary/1),
      do: {:ok, args},
      else:
        {:error,
         ["#{gen.name} recebe os argumentos [#{names}] (texto); recebeu #{inspect(args)}"]}
  end

  defp args(gen, args),
    do: {:error, ["\"args\" de #{gen.name} precisa ser lista; recebeu #{inspect(args)}"]}

  defp flags(gen, opts) when is_map(opts) do
    known = Map.new(gen.flags, &{to_string(&1.key), &1})

    {flags, errors} =
      Enum.reduce(opts, {[], []}, fn {key, value}, {flags, errors} ->
        case {known[to_string(key)], value} do
          {nil, _} ->
            valid = Enum.map_join(gen.flags, ", ", &to_string(&1.key))
            {flags, errors ++ ["#{gen.name} não tem a opção #{inspect(key)}. Opções: #{valid}"]}

          {%{type: :boolean, name: flag}, true} ->
            {flags ++ [flag], errors}

          {%{type: :boolean}, false} ->
            {flags, errors}

          {%{type: :string, name: flag}, value} when is_binary(value) ->
            {flags ++ [flag, value], errors}

          {%{type: type}, value} ->
            {flags,
             errors ++ ["opção #{key} de #{gen.name} é #{type}; recebeu #{inspect(value)}"]}
        end
      end)

    if errors == [], do: {:ok, flags}, else: {:error, errors}
  end

  defp flags(gen, opts),
    do: {:error, ["\"opts\" de #{gen.name} precisa ser objeto; recebeu #{inspect(opts)}"]}
end
