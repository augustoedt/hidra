if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Accounts.Install do
    @shortdoc "Instala o módulo accounts: autenticação, User, realms e perfis"

    @moduledoc """
    Instala o módulo `accounts` do Hidra (ADR 0021), sem RBAC:

        mix hidra.accounts.install --realms backoffice,product --auth password --yes

    Gera as contas pelo AshAuthentication, o `User` com `Hidra.Dsl.Account` (realm, status e um
    perfil por realm), os perfis com policies Ash (o dono lê e edita o próprio), o `Scope` e a code
    interface das contas. Para perfis de acesso e permissões, rode depois `mix hidra.rbac.install`.
    É o mesmo que `mix hidra.install --with accounts`.
    """

    use Igniter.Mix.Task

    @impl Igniter.Mix.Task
    def info(_argv, _parent) do
      %Igniter.Mix.Task.Info{
        group: :hidra,
        schema: [realms: :csv, auth: :csv, yes: :boolean],
        aliases: [y: :yes],
        composes: ["hidra.install"]
      }
    end

    @impl Igniter.Mix.Task
    def igniter(igniter) do
      Igniter.compose_task(
        igniter,
        "hidra.install",
        ["--with", "accounts"] ++ passthrough(igniter)
      )
    end

    @doc false
    def passthrough(igniter) do
      Enum.flat_map([:realms, :auth], fn key ->
        case igniter.args.options[key] do
          value when value in [nil, []] -> []
          value -> ["--#{key}", Enum.join(value, ",")]
        end
      end)
    end
  end
end
