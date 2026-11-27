defmodule Hidra.Resource do
  @moduledoc """
  Base resource do Hidra: use no lugar de `use Ash.Resource`.

      use Hidra.Resource, domain: MeuApp.Accounts, data_layer: AshPostgres.DataLayer

  Liga sempre o `Ash.Policy.Authorizer` e o `Hidra.Dsl.Permissions`, somados aos `authorizers` e
  `extensions` passados (sem duplicar). O resto das opções vai direto para o `use Ash.Resource`.
  Assim nenhum resource do projeto fica sem policies nem sem o bloco `permissions`
  (`rbac/authorizer-present`, `rbac/every-action-covered`).

  O projeto registra o módulo em `config :meu_app, base_resources: [Hidra.Resource]` (o
  `hidra.install` faz isso), para as ferramentas Igniter do Ash (`ash.gen.resource`,
  `ash.extend`) tratarem como resource quem usa `Hidra.Resource`
  (`ash/documentation/topics/advanced/writing-extensions.md`, seção Base Resources;
  `Ash.Resource.Igniter.resource_mods/1`).

  Próximas opções (fases seguintes): `tenant:` (fase 2b) e auditoria com AshPaperTrail (instalador).
  """

  @always_authorizers [Ash.Policy.Authorizer]
  @always_extensions [Hidra.Dsl.Permissions]

  defmacro __using__(opts) do
    {authorizers, opts} = Keyword.pop(opts, :authorizers, [])
    {extensions, opts} = Keyword.pop(opts, :extensions, [])

    authorizers = merge(@always_authorizers, authorizers, __CALLER__)
    extensions = merge(@always_extensions, extensions, __CALLER__)

    quote do
      use Ash.Resource,
          unquote(Keyword.merge(opts, authorizers: authorizers, extensions: extensions))
    end
  end

  # Expande os aliases recebidos para comparar com os módulos fixos e não duplicar.
  defp merge(always, given, caller) do
    given = given |> List.wrap() |> Enum.map(&Macro.expand(&1, caller))
    Enum.uniq(always ++ given)
  end
end
