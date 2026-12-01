defmodule Hidra.Modules.Rbac do
  @moduledoc """
  Módulo `rbac` do Hidra (perfis de acesso, catálogo de permissões e policies). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  @compile {:no_warn_undefined, Hidra.Modules.Rbac.Gen}

  alias Hidra.Dsl.Permissions.Info
  alias Hidra.Modules.Rbac.Gen, as: RbacGen
  alias Hidra.Rule

  @impl true
  def questions do
    [
      %{
        id: "label",
        text: "Como o recurso se chama nas telas, no plural (por exemplo, convites)?",
        why:
          "Vira a descrição das permissões (Ver convites, Gerenciar convites) e a área na tela de perfis de acesso.",
        type: "text",
        when: nil,
        answers: [
          %{
            value: "<resposta>",
            label: "texto livre",
            effect: %{resource_opts: %{"label" => "<resposta>"}}
          }
        ]
      }
    ]
  end

  @impl true
  def name, do: :rbac

  @impl true
  def requires, do: [:accounts]

  @impl true
  def description, do: "perfis de acesso, catálogo de permissões e policies"

  @rules [
    %Rule{
      id: "rbac/every-action-covered",
      mechanism: "Verifier (Hidra.Dsl.Permissions.Verifiers.EveryActionCovered)",
      origin: "Action nova nasce sem policy e o Ash a nega sem explicar",
      refs: [
        "ash/documentation/topics/security/policies.md",
        "ash/documentation/topics/advanced/writing-extensions.md"
      ],
      message: "Action sem permissão declarada.",
      why:
        "Toda action precisa dizer qual permissão exige ou que é pública. Uma action esquecida " <>
          "fica sem policy: o Ash nega a chamada e ninguém sabe qual permissão faltou.",
      fix:
        "Acrescente a action ao bloco `permissions`: `action :nome, :permissao_do_catalogo` ou, " <>
          "se qualquer um pode chamar, `public [:nome]`. Remova do bloco actions que não existem mais.",
      bad: """
      actions do
        defaults [:read, :create]
      end

      permissions do
        realm :backoffice
        action :read, :users_read
      end
      """,
      good: """
      permissions do
        realm :backoffice
        action :read, :users_read
        action :create, :users_manage
      end
      """
    },
    %Rule{
      id: "rbac/known-permission",
      mechanism: "Verifier (Hidra.Dsl.Permissions.Verifiers.KnownPermission)",
      origin: "Permissão digitada errado vira uma porta que ninguém consegue abrir",
      refs: [
        "ash/documentation/topics/security/policies.md",
        "ash/documentation/topics/advanced/writing-extensions.md"
      ],
      message: "Permissão fora do catálogo.",
      why:
        "As permissões são um catálogo fechado (`Ash.Type.Enum`). Uma permissão que não está nele " <>
          "não pode ser dada a nenhum papel, então a action fica inacessível.",
      fix:
        "Use uma permissão do catálogo configurado em `config :hidra, :permission_catalog` ou crie " <>
          "a nova com `mix hidra.gen.permission <nome> \"<descrição>\"`.",
      bad: """
      action :read, :user_read   # o catálogo tem :users_read
      """,
      good: """
      action :read, :users_read
      """
    },
    %Rule{
      id: "rbac/realm-matches",
      mechanism: "Verifier (Hidra.Dsl.Permissions.Verifiers.RealmMatches)",
      origin: "Realm inexistente separa papéis e contas que deveriam se encontrar",
      refs: [
        "ash/documentation/topics/security/policies.md",
        "ash/documentation/topics/advanced/writing-extensions.md"
      ],
      message: "Realm fora da configuração.",
      why:
        "O realm liga o resource aos papéis que podem ser atribuídos. Um realm que o projeto não " <>
          "declara não tem papéis, e nenhuma conta alcança a action.",
      fix:
        "Use um realm de `config :hidra, :realms` (por exemplo `realm :backoffice`) ou acrescente o " <>
          "novo realm à configuração junto com o tipo de conta dele.",
      bad: """
      permissions do
        realm :staff   # config :hidra, realms: [:backoffice, :product]
      end
      """,
      good: """
      permissions do
        realm :backoffice
      end
      """
    },
    %Rule{
      id: "rbac/no-role-check",
      mechanism: "Verifier (Hidra.Dsl.Permissions.Verifiers.NoRoleCheck)",
      origin: "Policy que compara papel ignora o catálogo e quebra quando o papel é editado",
      refs: [
        "ash/documentation/topics/security/policies.md",
        "ash/documentation/topics/advanced/writing-extensions.md"
      ],
      message: "Policy compara o papel do ator.",
      why:
        "Papéis são editáveis no banco: o que um papel pode fazer muda sem deploy. Uma policy que " <>
          "compara `^actor(:role)` ou usa `actor_attribute_equals(:role, ...)` ignora as permissões " <>
          "do papel e passa a decidir pelo nome dele.",
      fix:
        "Declare a permissão no bloco `permissions` (`action :update, :users_manage`) e dê a " <>
          "permissão aos papéis que precisam dela. Policies escritas à mão ficam só para escopo " <>
          "(de quais registros), nunca para papel.",
      bad: """
      policy action(:update) do
        authorize_if actor_attribute_equals(:role, :admin)
      end
      """,
      good: """
      permissions do
        realm :backoffice
        action :update, :users_manage
      end
      """
    },
    %Rule{
      id: "rbac/authorizer-present",
      mechanism: "Verifier (Hidra.Dsl.Permissions.Verifiers.AuthorizerPresent)",
      origin: "Bloco de permissões sem authorizer não protege nada",
      refs: [
        "ash/documentation/topics/security/policies.md",
        "ash/documentation/topics/advanced/writing-extensions.md"
      ],
      message: "Resource com permissões sem `Ash.Policy.Authorizer`.",
      why:
        "As policies geradas pelo bloco `permissions` só rodam com o `Ash.Policy.Authorizer`. Sem " <>
          "ele, o resource parece protegido e aceita qualquer chamada.",
      fix:
        "Acrescente `authorizers: [Ash.Policy.Authorizer]` ao `use Ash.Resource` (o `Hidra.Resource` já liga).",
      bad: """
      use Ash.Resource, domain: MeuApp.Accounts, extensions: [Hidra.Dsl.Permissions]
      """,
      good: """
      use Ash.Resource,
        domain: MeuApp.Accounts,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Hidra.Dsl.Permissions]
      """
    }
  ]

  @impl true
  def rules, do: @rules

  @impl true
  def generators do
    [
      %{
        name: "permission",
        task: Mix.Tasks.Hidra.Gen.Permission,
        requires: ["hidra.install já rodou (catálogo de permissões)"],
        generates: ["entrada no catálogo de permissões, com descrição"]
      }
    ]
  end

  @doc "Permissões do catálogo configurado em `config :hidra, :permission_catalog`."
  @spec catalog() :: [atom()]
  def catalog do
    case Application.get_env(:hidra, :permission_catalog) do
      nil -> []
      catalog -> catalog.values()
    end
  end

  @impl true
  def annotate_resource(resource) do
    if permissions?(resource), do: %{realm: Info.permissions_realm!(resource)}
  end

  @impl true
  def annotate_action(resource, action) do
    if permissions?(resource) do
      case Info.permission_for(resource, action) do
        :public -> %{public?: true}
        :internal -> %{internal?: true}
        :own -> %{own?: true}
        nil -> %{permission: nil}
        permission -> %{permission: permission}
      end
      |> then(&if(Info.own_for(resource, action), do: Map.put(&1, :own?, true), else: &1))
    end
  end

  @doc """
  Permissões do catálogo que nenhuma action usa. As reservadas são usadas pelo bypass gerado, e as
  de `:web_permissions` só na web (rota e menu, como `admin_access`).
  """
  @impl true
  def problems(manifest) do
    used =
      for %{action: %{custom: %{hidra: %{permission: p}}}} <- manifest.entrypoints,
          into: MapSet.new(),
          do: p

    skip =
      Hidra.Access.reserved_permissions() ++ Application.get_env(:hidra, :web_permissions, [])

    %{unused_permissions: Enum.reject(catalog(), &(MapSet.member?(used, &1) or &1 in skip))}
  end

  defp permissions?(resource), do: Hidra.Dsl.Permissions in Spark.extensions(resource)

  @impl true
  def gen_resource(igniter, ctx), do: RbacGen.resource(igniter, ctx)

  @impl true
  def gen_action(igniter, ctx), do: RbacGen.action(igniter, ctx)
end
