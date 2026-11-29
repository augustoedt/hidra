defmodule Hidra.Modules.Core do
  @moduledoc """
  Módulo `core` do Hidra (lint de uso do Ash, Boundary, geradores e hidra.check). Implementa `Hidra.Module` (ADR 0021).
  """

  @behaviour Hidra.Module

  alias Hidra.Rule

  @impl true
  def name, do: :core

  @impl true
  def requires, do: []

  @impl true
  def description, do: "lint de uso do Ash, Boundary, geradores e hidra.check"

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
      id: "ash/resource-authorized",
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

  @impl true
  def rules, do: @rules

  @impl true
  def generators do
    [
      %{
        name: "domain",
        task: Mix.Tasks.Hidra.Gen.Domain,
        requires: [],
        generates: ["domain com Hidra.Domain", "entrada em :ash_domains"]
      },
      %{
        name: "resource",
        task: Mix.Tasks.Hidra.Gen.Resource,
        requires: [],
        generates: [
          "resource Ash com read primária paginada e code interface no domain",
          "teste de acesso com Ash.Generator",
          "com o módulo rbac: Hidra.Resource, bloco permissions e permissões no catálogo"
        ]
      },
      %{
        name: "action",
        task: Mix.Tasks.Hidra.Gen.Action,
        requires: ["o resource existe", "com rbac: uma de --permission, --public ou --own"],
        generates: [
          "action vazia (o agente escreve o corpo)",
          "define :<action>_<singular> no domain",
          "com o módulo rbac: linha no bloco permissions"
        ]
      }
    ]
  end
end
