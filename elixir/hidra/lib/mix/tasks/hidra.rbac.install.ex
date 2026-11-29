if Code.ensure_loaded?(Igniter) do
  defmodule Mix.Tasks.Hidra.Rbac.Install do
    @shortdoc "Instala o módulo rbac: perfis de acesso, catálogo de permissões e policies"

    @moduledoc """
    Instala o módulo `rbac` do Hidra (ADR 0021), sobre o `accounts`:

        mix hidra.rbac.install --yes

    Gera o catálogo de permissões, os perfis de acesso (`Role`) e os seeds, liga o bloco
    `permissions` e o papel no `User`, o `Hidra.Access.Plug` no router e os testes de acesso. Traz o
    `accounts` junto se ele ainda não estiver instalado. É o mesmo que
    `mix hidra.install --with rbac`.
    """

    use Igniter.Mix.Task

    alias Mix.Tasks.Hidra.Accounts.Install, as: Accounts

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
        ["--with", "rbac"] ++ Accounts.passthrough(igniter)
      )
    end
  end
end
