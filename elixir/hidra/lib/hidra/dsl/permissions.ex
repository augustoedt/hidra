defmodule Hidra.Dsl.Permissions do
  @moduledoc """
  Extensão de resource do RBAC do Hidra: cada action exige uma permissão do catálogo, ou é
  declarada pública. O transformer gera as policies; o projeto não escreve policy de permissão.

      use Ash.Resource,
        domain: MeuApp.Accounts,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Hidra.Dsl.Permissions]

      permissions do
        realm :internal
        action :read, :users_read
        action [:create, :update], :users_manage
        public [:sign_in_with_password]
      end

  Para cada `action`, gera `policy action(actions) do authorize_if {Hidra.Access.Checks.Can,
  permission: p} end`; para `public`, `authorize_if always()`. Policies de escopo escritas à mão
  continuam valendo e se combinam com E.

  Configuração do projeto:

      config :hidra,
        permission_catalog: MeuApp.Access.Permission,   # Ash.Type.Enum
        realms: [:internal, :client]

  Documentação seguida: `ash/documentation/topics/advanced/writing-extensions.md`,
  `ash/documentation/topics/security/policies.md` e a spec `docs/spec/02-rbac.md` do Hidra.
  """

  @action %Spark.Dsl.Entity{
    name: :action,
    describe: "Exige `permission` para as actions listadas.",
    args: [:actions, :permission],
    target: Hidra.Dsl.Permissions.Action,
    schema: [
      actions: [
        type: {:wrap_list, :atom},
        required: true,
        doc: "Nome ou lista de nomes de action."
      ],
      permission: [type: :atom, required: true, doc: "Permissão do catálogo."]
    ],
    examples: ["action :read, :users_read", "action [:create, :update], :users_manage"]
  }

  @public %Spark.Dsl.Entity{
    name: :public,
    describe: "Actions que qualquer um pode chamar, declaradas de forma explícita.",
    args: [:actions],
    target: Hidra.Dsl.Permissions.Public,
    schema: [
      actions: [
        type: {:wrap_list, :atom},
        required: true,
        doc: "Nome ou lista de nomes de action."
      ]
    ],
    examples: ["public [:sign_in_with_password, :register_with_password]"]
  }

  @permissions %Spark.Dsl.Section{
    name: :permissions,
    describe: "Permissão exigida por cada action do resource.",
    schema: [
      realm: [type: :atom, required: true, doc: "Realm das contas que usam este resource."]
    ],
    entities: [@action, @public]
  }

  use Spark.Dsl.Extension,
    sections: [@permissions],
    transformers: [Hidra.Dsl.Permissions.Transformers.AddPolicies],
    verifiers: [
      Hidra.Dsl.Permissions.Verifiers.AuthorizerPresent,
      Hidra.Dsl.Permissions.Verifiers.EveryActionCovered,
      Hidra.Dsl.Permissions.Verifiers.KnownPermission,
      Hidra.Dsl.Permissions.Verifiers.RealmMatches,
      Hidra.Dsl.Permissions.Verifiers.NoRoleCheck
    ]
end
