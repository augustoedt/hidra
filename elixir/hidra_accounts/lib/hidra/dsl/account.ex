defmodule Hidra.Dsl.Account do
  @moduledoc """
  Extensão do resource de usuário (ADR 0015): um `User` para autenticar e um perfil por realm com
  os campos próprios de cada tipo de conta.

      use Ash.Resource,
        domain: MeuApp.Accounts,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [Hidra.Dsl.Account, Hidra.Dsl.Permissions]

      account do
        role_resource MeuApp.Access.Role
        default_role :member
        profile :backoffice, MeuApp.Accounts.BackofficeProfile
        profile :product, MeuApp.Accounts.ProductProfile
      end

  O transformer acrescenta, sem sobrescrever o que o resource já declarou (`add_new_*` do
  `Ash.Resource.Builder`):

    * o atributo `realm` (um dos realms dos perfis);
    * o atributo `status` (`:active` ou `:suspended`, padrão `:active`); conta suspensa perde
      todo acesso, porque `Hidra.Access.can?/2` responde `false` para ela;
    * `belongs_to :role` no `role_resource`;
    * um `has_one :<realm>_profile` por perfil;
    * o cálculo `profile` (`Ash.Type.Union`), que devolve o perfil do realm da conta;
    * a action `assign_role` (argumento `role_id`), com as validações de realm e de escalada;
    * com `default_role`, uma change que dá esse papel na criação quando nenhum foi passado.

  A action `assign_role` precisa estar no bloco `permissions` (`rbac/every-action-covered`).
  Para criar o perfil junto com a conta, a action de criação usa
  `argument :profile, :map` e `change Hidra.Account.Changes.ManageProfile`.

  O papel (`role_resource`) tem `key`, `realm`, `permissions` (lista de átomos) e `built_in?`.

  Documentação seguida: `ash/documentation/topics/advanced/writing-extensions.md`,
  `ash/documentation/how-to/polymorphic-relationships.livemd` e
  `ash/documentation/topics/resources/changes.md`.
  """

  @profile %Spark.Dsl.Entity{
    name: :profile,
    describe: "Perfil de um realm: o resource com os campos próprios daquele tipo de conta.",
    args: [:realm, :resource],
    target: Hidra.Dsl.Account.Profile,
    schema: [
      realm: [type: :atom, required: true, doc: "Realm da conta."],
      resource: [type: :atom, required: true, doc: "Resource do perfil, com `belongs_to :user`."]
    ],
    examples: ["profile :backoffice, MeuApp.Accounts.BackofficeProfile"]
  }

  @account %Spark.Dsl.Section{
    name: :account,
    describe: "Papel, realm e perfis do resource de usuário.",
    schema: [
      role_resource: [
        type: :atom,
        doc: "Resource de papéis do projeto (módulo rbac). Sem ele, a conta não tem papel."
      ],
      default_role: [type: :atom, doc: "`key` do papel dado na criação da conta."]
    ],
    entities: [@profile]
  }

  use Spark.Dsl.Extension,
    sections: [@account],
    transformers: [Hidra.Dsl.Account.Transformers.AddAccount],
    verifiers: [Hidra.Dsl.Account.Verifiers.ActiveOnlySubject]
end
