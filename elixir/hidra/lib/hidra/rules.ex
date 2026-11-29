defmodule Hidra.Rules do
  @moduledoc """
  Catálogo das regras do Hidra.

  É a fonte única do texto das regras: os checks Credo, o `mix hidra.check` e o
  `mix hidra.explain` leem daqui. Uma regra nova entra neste catálogo junto com o teste do
  caso proibido e do caso permitido (ver `docs/spec/05-lint-e-check.md` no repositório do Hidra).
  """

  alias Hidra.Rule

  @rules [
    %Rule{
      id: "ash/no-ash-in-web",
      refs: [
        "ash/documentation/topics/resources/code-interfaces.md",
        "ash/documentation/topics/security/actors-and-authorization.md"
      ],
      mechanism: "Credo (Hidra.Credo.Check.NoAshInWeb)",
      origin: "Telas consultando resources direto, sem policy de domain",
      message: "A web não chama Ash direto.",
      why:
        "Policies, tenant e actor são aplicados pela code interface do domain. Chamar `Ash.*` " <>
          "ou montar `Ash.Query`/`Ash.Changeset` na web espalha regra de negócio pela tela e " <>
          "facilita esquecer o actor.",
      fix:
        "Defina uma code interface no domain (`define :list_users, action: :read` em " <>
          "`MeuApp.Accounts`) e chame `MeuApp.Accounts.list_users(actor: actor)`. Para buscar um " <>
          "registro (no lugar de `Ash.get!`), `define :get_user, action: :read, get_by: [:id]` e " <>
          "`MeuApp.Accounts.get_user!(id, actor: actor)`. Filtro e ordenação " <>
          "viram argumentos ou preparations da action. Formulários continuam usando " <>
          "`AshPhoenix.Form.for_create/3` e `for_update/3`.",
      bad: """
      def mount(_params, _session, socket) do
        users =
          MeuApp.Accounts.User
          |> Ash.Query.filter(status == :active)
          |> Ash.read!(actor: socket.assigns.current_user)

        {:ok, assign(socket, users: users)}
      end
      """,
      good: """
      # MeuApp.Accounts
      resource MeuApp.Accounts.User do
        define :list_active_users, action: :list_active
      end

      # LiveView
      def mount(_params, _session, socket) do
        users = MeuApp.Accounts.list_active_users!(actor: socket.assigns.current_user)
        {:ok, assign(socket, users: users)}
      end
      """
    },
    %Rule{
      id: "ash/no-authorize-false-in-web",
      refs: [
        "ash/documentation/topics/security/actors-and-authorization.md",
        "ash/documentation/topics/security/policies.md"
      ],
      mechanism: "Credo (Hidra.Credo.Check.NoAuthorizeFalseInWeb)",
      origin: "padrão do framework",
      message: "A web não desliga a autorização.",
      why:
        "`authorize?: false` na web faz a tela enxergar e alterar o que o ator não pode. A " <>
          "decisão de pular a autorização pertence ao domain, onde fica visível e testada.",
      fix:
        "Passe o actor (`actor: current_user`) e deixe a policy decidir. Se a operação é de " <>
          "sistema de verdade, crie uma action no domain com policy própria (por exemplo " <>
          "`authorize_if always()` restrita a essa action) e chame a code interface dela.",
      bad: """
      MeuApp.Accounts.get_user!(id, authorize?: false)
      """,
      good: """
      MeuApp.Accounts.get_user!(id, actor: socket.assigns.current_user)
      """
    },
    %Rule{
      id: "docs/no-silent-disable",
      mechanism: "Credo (Hidra.Credo.Check.NoSilentDisable)",
      origin: "ADR 0002 do Hidra: desativar regra exige decisão registrada",
      message: "Regra desativada sem ADR.",
      why:
        "Um `# credo:disable-*` sem motivo registrado cala o lint para sempre e ninguém sabe " <>
          "por quê. O agente também não pode calar uma regra para terminar a tarefa.",
      fix:
        "Corrija o código para a regra passar. Se a exceção for legítima, registre a decisão " <>
          "em `docs/decisions/` e cite o ADR na mesma linha: " <>
          "`# credo:disable-for-next-line Credo.Check.X ADR-0004`.",
      bad: """
      # credo:disable-for-next-line
      def legacy_call, do: :ok
      """,
      good: """
      # credo:disable-for-next-line Credo.Check.Refactor.Nesting ADR-0004
      def legacy_call, do: :ok
      """
    },
    %Rule{
      id: "api/routes-in-domain",
      mechanism: "Verifier (Hidra.Domain.Verifiers.RoutesInDomain)",
      origin: "Recomendação do AshJsonApi: o domain é a superfície da API",
      refs: ["ash_json_api/documentation/topics/routing.md"],
      message: "Rota JSON:API declarada no resource.",
      why:
        "Com rotas no resource e no domain, a API fica espalhada e o agente não sabe onde " <>
          "procurar. O domain é a superfície da API; o resource cuida de dados e actions.",
      fix:
        "Mova o bloco `json_api do routes ... end` do resource para o domain, dentro de " <>
          "`base_route \"/caminho\", Resource do ... end`, e deixe no resource só `json_api do type \"tipo\" end`.",
      bad: """
      # resource
      json_api do
        type "user"
        routes do
          base "/users"
          index :read
        end
      end
      """,
      good: """
      # domain
      json_api do
        routes do
          base_route "/users", MeuApp.Accounts.User do
            index :read
          end
        end
      end
      """
    },
    %Rule{
      id: "api/index-paginated",
      mechanism: "Verifier (Hidra.Domain.Verifiers.IndexPaginated)",
      origin: "Listagem sem paginação devolve a tabela inteira",
      refs: [
        "ash/documentation/topics/actions/read-actions.md",
        "ash/documentation/topics/advanced/pagination.livemd",
        "ash_json_api/documentation/topics/routing.md"
      ],
      message: "Rota `index` sem paginação.",
      why:
        "Uma rota `index` sobre uma read sem `pagination` devolve " <>
          "todos os registros numa resposta: fica lenta conforme a tabela cresce e não tem " <>
          "como o front pedir a próxima página.",
      fix:
        "Aponte a rota para uma read action com `pagination offset?: true, keyset?: true, " <>
          "default_limit: 25, countable: :by_default`.",
      bad: """
      read :list do
        prepare build(sort: [inserted_at: :desc])
      end

      # domain
      index :list
      """,
      good: """
      read :list do
        prepare build(sort: [inserted_at: :desc])
        pagination offset?: true, keyset?: true, default_limit: 25, countable: :by_default
      end
      """
    },
    %Rule{
      id: "api/no-aggregates-in-bulk-routes",
      mechanism: "Verifier (Hidra.Domain.Verifiers.NoAggregatesInBulkRoutes)",
      origin:
        "O AshJsonApi roda patch e delete em lote e não carrega aggregates nelas " <>
          "(500 `does not allow subqueries in from`)",
      refs: [
        "ash_json_api/documentation/dsls/DSL-AshJsonApi.Domain.md",
        "ash/documentation/topics/resources/aggregates.md"
      ],
      message: "Rota `patch` ou `delete` devolve aggregates.",
      why:
        "A resposta de `patch` e `delete` usa os `default_fields` da rota ou, sem eles, os do " <>
          "resource. Quando esses campos incluem um aggregate, o AshJsonApi tenta carregá-lo na " <>
          "operação em lote e a rota falha com erro 500.",
      fix:
        "Declare `default_fields` na rota só com atributos e calculations, por exemplo " <>
          "`patch :update, default_fields: [:id, :name, :permissions]`. O front relê o registro pela " <>
          "rota `get` se precisar do aggregate.",
      bad: """
      # resource
      json_api do
        type "role"
        default_fields [:id, :name, :user_count]
      end

      # domain
      patch :update
      """,
      good: """
      patch :update, default_fields: [:id, :name, :permissions]
      """
    },
    %Rule{
      id: "api/authorizer-required",
      mechanism: "Verifier (Hidra.Domain.Verifiers.AuthorizerRequired)",
      origin: "Rota pública sem policy expõe dados sem checagem",
      refs: [
        "ash/documentation/topics/security/policies.md",
        "ash/documentation/topics/security/actors-and-authorization.md"
      ],
      message: "Resource exposto na API sem policies.",
      why:
        "Sem `Ash.Policy.Authorizer` e policies, qualquer requisição autenticada (ou não) lê e " <>
          "altera o resource pela API. A autorização precisa existir antes da rota.",
      fix:
        "Use `authorizers: [Ash.Policy.Authorizer]` no resource e escreva um bloco `policies` " <>
          "cobrindo as actions expostas. Na fase 3 do Hidra, o bloco `permissions` gera essas policies.",
      bad: """
      use Ash.Resource, domain: MeuApp.Accounts, extensions: [AshJsonApi.Resource]
      """,
      good: """
      use Ash.Resource,
        domain: MeuApp.Accounts,
        authorizers: [Ash.Policy.Authorizer],
        extensions: [AshJsonApi.Resource]

      policies do
        policy action_type(:read) do
          authorize_if actor_present()
        end
      end
      """
    },
    %Rule{
      id: "api/primary-read-plain",
      mechanism: "Verifier (Hidra.Domain.Verifiers.PrimaryReadPlain)",
      origin: "O Ash usa o read primário em relacionamentos, policies e na API",
      refs: [
        "ash/documentation/topics/actions/read-actions.md",
        "ash/documentation/topics/resources/relationships.md"
      ],
      message: "O read primário tem preparation ou filtro.",
      why:
        "O read primário é usado por relacionamentos, `get`, policies e rotas sem action " <>
          "explícita. Uma ordenação, preparation ou filtro nele muda o resultado de tudo isso " <>
          "sem ninguém perceber.",
      fix:
        "Deixe o read primário simples (`defaults [:read]` ou `read :read, primary?: true` sem " <>
          "`prepare` nem `filter`) e crie uma action própria para a listagem: " <>
          "`read :list do prepare build(sort: [inserted_at: :desc]) end`.",
      bad: """
      read :read do
        primary? true
        prepare build(sort: [inserted_at: :desc])
      end
      """,
      good: """
      defaults [:read]

      read :list do
        prepare build(sort: [inserted_at: :desc])
        pagination offset?: true, default_limit: 25
      end
      """
    },
    %Rule{
      id: "api/no-authorize-false-default",
      mechanism: "Verifier (Hidra.Domain.Verifiers.NoAuthorizeFalseDefault)",
      origin: "`authorize?: false` escondido no default_options de uma code interface",
      refs: ["ash/documentation/topics/resources/code-interfaces.md"],
      message: "Code interface desliga a autorização em `default_options`.",
      why:
        "O `default_options` é mesclado a toda chamada da função gerada. Com `authorize?: false` " <>
          "ali, a web pula as policies sem que isso apareça em lugar nenhum da chamada.",
      fix:
        "Tire `authorize?: false` do `default_options`. Operação de sistema roda com " <>
          "`actor: Hidra.Access.system_actor()`, coberto pelo bypass das permissões reservadas.",
      bad: """
      define :get_user, action: :read, get_by: [:id], default_options: [authorize?: false]
      """,
      good: """
      define :get_user, action: :read, get_by: [:id]
      """
    },
    %Rule{
      id: "api/explicit-public-fields",
      mechanism: "Verifier (Hidra.Domain.Verifiers.ExplicitPublicFields)",
      origin: "Campo secreto marcado `public? true` aparece na API",
      refs: ["ash/documentation/topics/security/sensitive-data.md"],
      message: "Campo secreto exposto como público.",
      why:
        "O AshJsonApi publica todo campo `public? true`. Hash de senha, token e segredo nunca " <>
          "devem sair pela API, nem por engano num `public? true` copiado.",
      fix:
        "Remova `public? true` do campo (o padrão é privado) e marque `sensitive? true`. A lista " <>
          "de nomes vigiados é configurável em `config :hidra, :secret_fields`.",
      bad: """
      attribute :hashed_password, :string, public?: true
      """,
      good: """
      attribute :hashed_password, :string, sensitive?: true, allow_nil?: false
      """
    },
    %Rule{
      id: "boundary/forbidden-reference",
      mechanism: "Boundary (compilador :boundary), lido pela etapa compile do hidra.check",
      origin: "A web referenciando resources e o Repo direto, fora da code interface",
      refs: [
        "boundary/README.md",
        "ash/documentation/topics/resources/code-interfaces.md",
        "ash_phoenix/documentation/dsls/DSL-AshPhoenix.md"
      ],
      message: "Referência a um módulo interno de outro boundary.",
      why:
        "A web depende só dos domains. Resources, `Repo` e módulos internos ficam atrás da code " <>
          "interface, onde estão as policies, o tenant e o actor. Uma referência direta, até um " <>
          "`%Resource{}`, prende a tela à estrutura interna do domain.",
      fix:
        "Chame a code interface do domain (`MeuApp.Accounts.list_users!(actor: actor)`). Para " <>
          "formulários, ligue a extensão `AshPhoenix` no domain e use " <>
          "`MeuApp.Accounts.form_to_create_user(actor: actor)`. Se outro boundary precisa mesmo " <>
          "do módulo, exporte-o em `use Boundary, exports: [...]` do dono e registre o motivo num ADR.",
      bad: """
      def new_user, do: AshPhoenix.Form.for_create(MeuApp.Accounts.User, :create)
      """,
      good: """
      # domain: use Ash.Domain, extensions: [AshPhoenix]
      def new_user(actor), do: MeuApp.Accounts.form_to_create_user(actor: actor)
      """
    },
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
      id: "rbac/resource-authorized",
      mechanism: "Verifier (Hidra.Domain.Verifiers.ResourceAuthorized)",
      origin: "Resource criado com `use Ash.Resource` puro fica aberto a qualquer chamada",
      refs: ["ash/documentation/topics/security/actors-and-authorization.md"],
      message: "Resource sem authorizer.",
      why:
        "Sem `Ash.Policy.Authorizer`, o Ash aceita qualquer chamada ao resource, de qualquer ator. " <>
          "Com o authorizer, uma action sem policy é negada, então esquecer a permissão fecha em vez " <>
          "de abrir.",
      fix:
        "Troque `use Ash.Resource` por `use Hidra.Resource`, que liga o authorizer e o bloco " <>
          "`permissions`, e declare a permissão de cada action no bloco.",
      bad: """
      use Ash.Resource, domain: MeuApp.Accounts, data_layer: AshPostgres.DataLayer
      """,
      good: """
      use Hidra.Resource, domain: MeuApp.Accounts, data_layer: AshPostgres.DataLayer

      permissions do
        realm :backoffice
        action :read, :users_read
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
    },
    %Rule{
      id: "check/format",
      mechanism: "hidra.check: mix format --check-formatted",
      origin: "padrão do framework",
      message: "Arquivo não formatado.",
      why:
        "Formatação divergente gera diff sem mudança de comportamento e esconde a mudança real.",
      fix: "Rode `mix format` e confira o diff."
    },
    %Rule{
      id: "check/compile",
      refs: ["spark/lib/spark/dsl/verifier.ex", "boundary/README.md"],
      mechanism: "hidra.check: mix compile --warnings-as-errors --all-warnings",
      origin: "padrão do framework",
      message: "A compilação emitiu erro ou aviso.",
      why:
        "Aviso de compilação costuma ser bug (variável não usada, função inexistente, " <>
          "cláusula que nunca casa). Os verifiers do Ash e do Hidra também falham aqui.",
      fix: "Corrija o aviso no arquivo e linha indicados; não use `@compile` para escondê-lo."
    },
    %Rule{
      id: "check/boundary-config",
      mechanism: "hidra.check: leitura de `compilers` no mix.exs",
      origin: "padrão do framework",
      refs: ["boundary/README.md"],
      message: "Projeto Ash sem o compilador do Boundary.",
      why:
        "Sem o compilador `:boundary`, a fronteira web → domains não é verificada e a regra " <>
          "`boundary/forbidden-reference` nunca dispara.",
      fix:
        "Adicione `{:boundary, \"~> 0.12\", runtime: false}` às deps e " <>
          "`compilers: [:boundary] ++ Mix.compilers()` ao `project/0` do mix.exs. Depois declare " <>
          "as fronteiras: `use Boundary, deps: [], exports: [Accounts]` no módulo raiz do app, " <>
          "`use Boundary, deps: [], exports: []` em cada domain e " <>
          "`use Boundary, deps: [MeuApp], exports: [Endpoint]` no módulo da web."
    },
    %Rule{
      id: "check/credo-config",
      mechanism: "hidra.check: leitura do .credo.exs",
      origin: "padrão do framework",
      message: "O `.credo.exs` não liga o plugin do Hidra.",
      why: "Sem o plugin, as regras do Hidra não rodam e o check passaria sem verificar nada.",
      fix:
        "Crie ou ajuste o `.credo.exs` na raiz do projeto Elixir: " <>
          "`%{configs: [%{name: \"default\", plugins: [{Hidra.Credo, []}]}]}`."
    },
    %Rule{
      id: "check/credo",
      mechanism: "hidra.check: mix credo --strict --format json",
      origin: "padrão do framework",
      message: "O Credo não terminou.",
      why: "Sem a saída do Credo não dá para saber se as regras passaram.",
      fix:
        "Rode `mix credo --strict` e corrija o erro mostrado em `detail` (config inválida, arquivo que não compila)."
    },
    %Rule{
      id: "api/contract-versioned",
      refs: ["ash_json_api/documentation/topics/open-api.md"],
      mechanism: "hidra.check: mix hidra.openapi --check",
      origin: "padrão do framework",
      message: "O contrato da API (priv/openapi.json) está desatualizado.",
      why:
        "O front gera o SDK a partir desse arquivo. Com ele velho, o front compila contra uma " <>
          "API que não existe mais e quebra só em produção.",
      fix:
        "Rode `mix hidra.openapi`, regenere o SDK do front e commite os dois junto com a " <>
          "mudança da API."
    },
    %Rule{
      id: "check/openapi-config",
      refs: ["ash_json_api/documentation/topics/open-api.md"],
      mechanism: "mix hidra.openapi",
      origin: "padrão do framework",
      message: "Não deu para gerar o contrato da API.",
      why:
        "Sem router do AshJsonApi com `open_api_spex`, o `priv/openapi.json` não pode ser gerado.",
      fix:
        "Tenha um router com `use AshJsonApi.Router` e `{:open_api_spex, \"~> 3.16\"}` nas " <>
          "dependências; com mais de um router, passe `--router`."
    },
    %Rule{
      id: "check/codegen",
      refs: ["ash/documentation/topics/development/generators.md"],
      mechanism: "hidra.check: mix ash.codegen --check",
      origin: "padrão do framework",
      message: "Há mudanças nos resources sem migração gerada.",
      why: "O banco e os resources divergem: a mudança funciona no teste e quebra no deploy.",
      fix: "Rode `mix ash.codegen <nome_da_mudanca>` e revise a migração gerada."
    },
    %Rule{
      id: "check/test",
      mechanism: "hidra.check: mix test",
      origin: "padrão do framework",
      message: "Teste falhando.",
      why: "A mudança quebrou um comportamento coberto por teste.",
      fix:
        "Rode `mix test <arquivo>:<linha>` para ver a falha. Corrija o código; mude o teste só " <>
          "se o comportamento esperado mudou de propósito."
    }
  ]

  # Dono de cada regra (ADR 0021): `rbac/*` é do módulo rbac; as regras de rota JSON:API e do
  # contrato são do módulo api; o resto (uso do Ash, Boundary, docs, etapas do check) é do núcleo.
  @api_rules ~w(api/routes-in-domain api/index-paginated api/no-aggregates-in-bulk-routes
                api/authorizer-required api/explicit-public-fields api/contract-versioned
                check/openapi-config)

  @rules Enum.map(@rules, fn rule ->
           module =
             cond do
               String.starts_with?(rule.id, "rbac/") -> :rbac
               rule.id in @api_rules -> :api
               true -> :core
             end

           %{rule | module: module}
         end)

  @by_id Map.new(@rules, &{&1.id, &1})

  @doc "Todas as regras, na ordem do catálogo."
  @spec all() :: [Rule.t()]
  def all, do: @rules

  @doc "Regras dos módulos ligados (`Hidra.Modules.resolve/1`), na ordem do catálogo."
  @spec for_modules([atom()]) :: [Rule.t()]
  def for_modules(modules), do: Enum.filter(@rules, &(&1.module in modules))

  @doc "Busca uma regra pelo id."
  @spec fetch(String.t()) :: {:ok, Rule.t()} | :error
  def fetch(id), do: Map.fetch(@by_id, id)

  @doc "Busca uma regra pelo id e falha se ela não existir."
  @spec fetch!(String.t()) :: Rule.t()
  def fetch!(id) do
    case fetch(id) do
      {:ok, rule} -> rule
      :error -> raise ArgumentError, "regra desconhecida: #{inspect(id)}"
    end
  end

  @doc "Ids parecidos com o informado, para sugerir quando o id não existe."
  @spec similar(String.t()) :: [String.t()]
  def similar(id) do
    @rules
    |> Enum.map(& &1.id)
    |> Enum.filter(&(String.jaro_distance(&1, id) > 0.75 or String.contains?(&1, id)))
  end
end
