defmodule Hidra.Dsl.Permissions do
  @moduledoc """
  Extensão de resource do RBAC do Hidra: cada action exige uma permissão do catálogo, ou é
  declarada pública. O transformer gera as policies; o projeto não escreve policy de permissão.

      use Ash.Resource,
        domain: MeuApp.Accounts,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Hidra.Dsl.Permissions]

      permissions do
        realm :backoffice
        action :read, :users_read
        action [:create, :update], :users_manage
        public [:lookup_by_email]
        internal [:get_by_subject, :sign_in_with_password]
      end

  Para cada `action`, gera `policy action(actions) do authorize_if {Hidra.Access.Checks.Can,
  permission: p} end`; para `public`, `authorize_if always()`; para `internal`, nada: a action só
  passa por bypass (o do AshAuthentication no login ou o das permissões reservadas; ADR 0017).
  Policies de escopo escritas à mão
  continuam valendo e se combinam com E.

  Configuração do projeto:

      config :hidra,
        permission_catalog: MeuApp.Access.Permission,   # Ash.Type.Enum
        realms: [:backoffice, :product]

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

  @internal %Spark.Dsl.Entity{
    name: :internal,
    describe:
      "Actions sem policy gerada: só passam por bypass (fluxo do AshAuthentication ou ator de sistema).",
    args: [:actions],
    target: Hidra.Dsl.Permissions.Internal,
    schema: [
      actions: [
        type: {:wrap_list, :atom},
        required: true,
        doc: "Nome ou lista de nomes de action."
      ]
    ],
    examples: ["internal [:get_by_subject, :sign_in_with_password, :register_with_password]"]
  }

  @own %Spark.Dsl.Entity{
    name: :own,
    describe:
      "Actions que valem para o próprio ator: o próprio usuário, ou registros dele por `via`.",
    args: [:actions],
    target: Hidra.Dsl.Permissions.Own,
    schema: [
      actions: [
        type: {:wrap_list, :atom},
        required: true,
        doc: "Nome ou lista de nomes de action."
      ],
      via: [type: :atom, doc: "Relacionamento do registro até o ator (ex.: `:user` num perfil)."]
    ],
    examples: ["own [:change_password]", "own [:read, :update], via: :user"]
  }

  @permissions %Spark.Dsl.Section{
    name: :permissions,
    describe: "Permissão exigida por cada action do resource.",
    schema: [
      realm: [type: :atom, required: true, doc: "Realm das contas que usam este resource."]
    ],
    entities: [@action, @public, @internal, @own]
  }

  use Spark.Dsl.Extension,
    sections: [@permissions],
    transformers: [
      Hidra.Dsl.Permissions.Transformers.AddAccountRole,
      Hidra.Dsl.Permissions.Transformers.AddPolicies
    ],
    verifiers: [
      Hidra.Dsl.Permissions.Verifiers.AuthorizerPresent,
      Hidra.Dsl.Permissions.Verifiers.EveryActionCovered,
      Hidra.Dsl.Permissions.Verifiers.KnownPermission,
      Hidra.Dsl.Permissions.Verifiers.RealmMatches,
      Hidra.Dsl.Permissions.Verifiers.NoRoleCheck
    ]
end
