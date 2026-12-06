if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Gen.Action do
    @shortdoc "Acrescenta uma action a um resource, com permissão e code interface"

    @moduledoc """
    Acrescenta uma action a um resource do Hidra.

        mix hidra.gen.action Accounts.User deactivate --type update --permission users_manage --yes
        mix hidra.gen.action Accounts.Invitation accept --type update --own --yes
        mix hidra.gen.action Accounts.Invitation lookup --type read --public --yes

    `--type`: `read`, `create`, `update`, `destroy` ou `action` (generic). Com o módulo ratelimit,
    `--rate-limit 30/min` limita as chamadas da action (bloco `rate_limit`). Exige uma de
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
          rate_limit: :string,
          yes: :boolean
        ],
        aliases: [y: :yes]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      opts = igniter.args.options
      resource = Domain.module(igniter, igniter.args.positional.resource)
      name = String.to_atom(igniter.args.positional.name)
      type = opts[:type] || "update"

      with :ok <- check_type(type),
           {true, igniter} <- Gen.exists?(igniter, resource),
           {:ok, igniter} <- access(igniter, %{resource: resource, name: name, opts: opts}) do
        domain = resource |> Module.split() |> Enum.drop(-1) |> Module.concat()
        {_plural, singular} = Gen.names(resource)

        igniter
        |> Ash.Resource.Igniter.add_new_action(resource, name, template(type, name))
        |> Gen.add_define(
          domain,
          resource,
          :"#{name}_#{singular}",
          "define :#{name}_#{singular}, action: #{inspect(name)}"
        )
        |> rate_limit(resource, name, opts[:rate_limit])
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

    defp rate_limit(igniter, resource, name, text) do
      case Gen.add_rate_limit(igniter, resource, name, text) do
        {:error, message} -> Igniter.add_issue(igniter, message)
        igniter -> igniter
      end
    end

    defp check_type(type) when type in @types, do: :ok

    defp check_type(type),
      do: {:error, "--type #{type} não existe. Use #{Enum.join(@types, ", ")}."}

    # Quem pode chamar a action: o módulo que implementa `gen_action` (o rbac, com
    # `--permission`, `--public` ou `--own`); sem ele, vale a policy do resource e as flags não se
    # aplicam.
    defp access(igniter, ctx) do
      case Gen.hooks(igniter, :gen_action, 2) do
        [] ->
          if Enum.any?([:permission, :public, :own], &ctx.opts[&1]),
            do:
              {:error,
               "--permission, --public e --own são do módulo rbac, que não está ligado. " <>
                 "Sem elas, a action segue a policy do resource; ou rode `mix hidra.rbac.install --yes`."},
            else: {:ok, igniter}

        hooks ->
          Enum.reduce_while(hooks, {:ok, igniter}, &run_hook(&1, &2, ctx))
      end
    end

    defp run_hook(hook, {:ok, igniter}, ctx) do
      case hook.gen_action(igniter, ctx) do
        {:error, message} -> {:halt, {:error, message}}
        igniter -> {:cont, {:ok, igniter}}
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
