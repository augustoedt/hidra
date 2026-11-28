if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Action do
    @shortdoc "Acrescenta uma action a um resource, com permissão e code interface"

    @moduledoc """
    Acrescenta uma action a um resource do Hidra.

        mix hidra.gen.action Accounts.User deactivate --type update --permission users_manage --yes
        mix hidra.gen.action Accounts.Invitation accept --type update --own --yes
        mix hidra.gen.action Accounts.Invitation lookup --type read --public --yes

    `--type`: `read`, `create`, `update`, `destroy` ou `action` (generic). Exige uma de
    `--permission p` (criada no catálogo se faltar), `--public` ou `--own`. Acrescenta a linha no
    bloco `permissions` e `define :<action>_<singular>` no domain. A action nasce vazia
    (`accept []`, ou `run` que devolve `:ok`): o agente escreve só o corpo. Idempotente.
    """

    use Igniter.Mix.Task

    alias Hidra.Gen.Igniter, as: Gen
    alias Mix.Tasks.Hidra.Gen.Domain

    @types ~w(read create update destroy action)

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        positional: [:resource, :name],
        schema: [
          type: :string,
          permission: :string,
          public: :boolean,
          own: :boolean,
          yes: :boolean
        ],
        aliases: [y: :yes],
        composes: ["hidra.gen.permission"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      opts = igniter.args.options
      resource = Domain.module(igniter, igniter.args.positional.resource)
      name = String.to_atom(igniter.args.positional.name)
      type = opts[:type] || "update"

      with :ok <- check_type(type),
           {:ok, line, igniter} <- permission_line(igniter, name, opts),
           {true, igniter} <- Gen.exists?(igniter, resource) do
        domain = resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
        {_plural, singular} = Gen.names(resource)

        igniter
        |> Ash.Resource.Igniter.add_new_action(resource, name, template(type, name))
        |> Gen.add_permission_line(resource, line)
        |> Gen.add_define(
          domain,
          resource,
          :"#{name}_#{singular}",
          "define :#{name}_#{singular}, action: #{inspect(name)}"
        )
      else
        {:error, message} ->
          Igniter.add_issue(igniter, message)

        {false, igniter} ->
          Igniter.add_issue(
            igniter,
            "#{inspect(resource)} não existe. Crie com `mix hidra.gen.resource #{inspect(resource)} --yes`."
          )
      end
    end

    defp check_type(type) when type in @types, do: :ok

    defp check_type(type),
      do: {:error, "--type #{type} não existe. Use #{Enum.join(@types, ", ")}."}

    defp permission_line(igniter, name, opts) do
      cond do
        opts[:public] ->
          {:ok, "public [#{inspect(name)}]", igniter}

        opts[:own] ->
          {:ok, "own [#{inspect(name)}]", igniter}

        permission = opts[:permission] ->
          igniter = Igniter.compose_task(igniter, "hidra.gen.permission", [permission])
          {:ok, "action #{inspect(name)}, :#{permission}", igniter}

        true ->
          {:error,
           "Informe quem pode chamar #{inspect(name)}: --permission <nome>, --public ou --own " <>
             "(rbac/every-action-covered exige toda action no bloco permissions)."}
      end
    end

    defp template("read", name), do: "read #{inspect(name)}"
    defp template("destroy", name), do: "destroy #{inspect(name)}"

    defp template("action", name) do
      """
      action #{inspect(name)} do
        run fn _input, _context -> :ok end
      end
      """
    end

    defp template(type, name) do
      """
      #{type} #{inspect(name)} do
        accept []
      end
      """
    end
  end
end
