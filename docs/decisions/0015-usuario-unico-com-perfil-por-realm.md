# ADR 0015 — Um usuário para autenticar, um perfil por realm para os dados próprios

- **Data:** 2026-11-27
- **Status:** aceita (especificação)
- **Vigente hoje:** a decisão vale; os realms padrão passaram a `backoffice` e `product`, e os perfis a `BackofficeProfile` e `ProductProfile` ([ADR 0019](0019-nomes-de-realms-e-termos-do-admin.md)). O texto abaixo já usa os nomes novos.

## Contexto

A spec oferecia duas formas de contas, pela flag `--users`:

- `split`: um resource por tipo de conta (por exemplo, admin e usuário comum). Cada tipo tem os
  próprios campos, mas também a própria autenticação, os próprios tokens e as próprias telas de
  login, repetidos.
- `unified`: um `User` com `realm`. Autenticação única, mas todos os tipos com os mesmos campos.

A questão em aberto era se o `unified` atendia os casos. O guia "Define Polymorphic
Relationships" do Ash mostra o padrão que resolve as duas pontas: um resource base com o que é
comum e um resource específico por tipo, ligados por um cálculo `Ash.Type.Union`. O padrão já
era usado na prática para separar administradores de usuários comuns.

## Decisão

- Há um modelo só de contas. A flag `--users split|unified` sai, e entra `--realms`.
- `MeuApp.Accounts.User` é o único resource de autenticação (AshAuthentication, tokens), com
  `realm`, `role_id` e os campos comuns (email, nome, status).
- Cada realm tem um perfil próprio com os campos daquele tipo de conta, por exemplo
  `MeuApp.Accounts.BackofficeProfile` e `MeuApp.Accounts.ProductProfile`, cada um com
  `belongs_to :user` e identity única em `user_id`.
- `Hidra.Dsl.Account` gera a parte repetitiva a partir do que o resource declara:

  ```elixir
  account do
    profile :backoffice, MeuApp.Accounts.BackofficeProfile
    profile :product, MeuApp.Accounts.ProductProfile
  end
  ```

  Com isso, gera um `has_one` por perfil, o cálculo `profile` (union) que devolve o perfil do
  realm da conta e a validação de que o perfil criado é o do realm do usuário.
- A criação de conta cria o usuário e o perfil na mesma action. O perfil é criado num
  `after_action` com o ator de sistema, depois que o usuário foi criado e autorizado: um
  `manage_relationship` aninhado cairia nas policies do perfil, e o contexto do login do
  AshAuthentication não chega até ele (conferido no projeto gerado, 2026-11-27).
- `--realms` lista os realms gerados (padrão `backoffice,product`). Cada realm tem o próprio perfil e
  os próprios papéis.

## Consequências

- Armadilha: as dependências de um cálculo não passam por autorização (guia Policies, seção
  References to related data & fields). O perfil carregado pelo cálculo `profile` não passa pelas
  policies do perfil. Hoje isso é coerente, porque ler o perfil exige o mesmo que ler o usuário.
  Se um campo do perfil precisar de restrição própria, ela tem de estar no `User` ou num field
  policy, nunca só nas policies do perfil.
- Login, tokens, sessão e `Hidra.Access` lidam com um resource só, qualquer que seja o tipo de conta.
- Um tipo de conta novo é um realm e um perfil novos, sem nova autenticação.
- O RBAC não muda: o papel continua na conta, e o realm continua separando papéis.
- Com tenancy (fase 2b), o realm de plataforma não tem tenant e os realms de tenant têm
  `tenant_id` obrigatório no `User` ([07](../spec/07-multitenancy.md#contas-e-tenancy)).

## Como verificar

- O teste do `hidra.install --realms backoffice,product` gera um `User`, os dois perfis e o cálculo
  `profile`, e cria uma conta de cada realm com o perfil certo.
- Criar uma conta com o perfil de outro realm falha na validação.
