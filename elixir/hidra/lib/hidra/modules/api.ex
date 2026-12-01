defmodule Hidra.Modules.Api do
  @moduledoc """
  Módulo `api` do Hidra (JSON:API e contrato openapi.json). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  alias Hidra.Modules.Api.Gen, as: ApiGen
  alias Hidra.Rule

  @impl true
  def questions do
    [
      %{
        id: "api",
        text:
          "Este recurso precisa aparecer na API (um app, um front ou outro sistema vai consumir)?",
        why:
          "Com --api o gerador escreve as rotas JSON:API e o teste delas; sem, o recurso fica só no servidor.",
        type: "choice",
        when: nil,
        answers: [
          %{value: "sim", label: "Sim", effect: %{resource_opts: %{"api" => true}}},
          %{value: "nao", label: "Não", effect: %{}}
        ]
      }
    ]
  end

  @impl true
  def name, do: :api

  @impl true
  def requires, do: []

  @impl true
  def description, do: "JSON:API e contrato openapi.json"

  @compile {:no_warn_undefined, [Hidra.Modules.Api.Gen]}

  @impl true
  def gen_context(igniter, ctx), do: ApiGen.context(igniter, ctx)

  @rules [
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
    }
  ]

  @impl true
  def rules, do: @rules
end
