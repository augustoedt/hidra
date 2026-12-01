defmodule Hidra.Module do
  @moduledoc """
  Contrato de um módulo do Hidra (ADR 0021). O núcleo conhece os módulos pelo contrato, nunca pelo
  código deles: cada pacote (`hidra_accounts`, `hidra_rbac`...) implementa este behaviour, e o
  núcleo usa os que estiverem carregados (`Hidra.Modules`).

  Um módulo declara o nome, as dependências e, opcionalmente: as regras de lint dele, os
  geradores (para o `mix hidra.gen --list` e o `hidra.plan`), a anotação de resources e actions no
  manifest (`custom.hidra`, lido pelo `mix hidra.info`), os problemas que ele acha no manifest e o
  que ele acrescenta aos geradores do núcleo (`hidra.gen.resource`, `hidra.gen.action`).
  """

  @doc "Nome do módulo em `config :hidra, :modules` e no `--with`."
  @callback name() :: atom()

  @doc "Módulos que este exige (entram juntos)."
  @callback requires() :: [atom()]

  @doc "Uma linha sobre o que o módulo faz."
  @callback description() :: String.t()

  @doc "Regras de lint do módulo (o campo `module` é preenchido pelo núcleo)."
  @callback rules() :: [Hidra.Rule.t()]

  @doc "Geradores do módulo: `%{name, task, requires, generates}`."
  @callback generators() :: [map()]

  @doc "Anotação de um resource no manifest (`custom.hidra`), ou `nil`."
  @callback annotate_resource(module()) :: map() | nil

  @doc "Anotação de uma action no manifest (`custom.hidra`), ou `nil`."
  @callback annotate_action(module(), atom()) :: map() | nil

  @doc "Problemas que o módulo acha no manifest (chaves somadas ao `problems` do `hidra.info`)."
  @callback problems(Ash.Info.Manifest.t()) :: map()

  @doc """
  O que o módulo acrescenta a um resource criado pelo `hidra.gen.resource`: devolve o igniter.
  `ctx` traz `resource`, `domain`, `plural`, `singular`, `realm` e `permissions` (prefixo).
  """
  @callback gen_resource(Igniter.t(), map()) :: Igniter.t()

  @doc """
  Roda antes do acesso no `hidra.gen.resource`: o módulo muda o resource e o `ctx` (o tenant põe a
  multitenancy, o tenant dos testes em `ctx.test_tenant`, linhas a mais no `setup` em
  `ctx.test_setup`, um mapa somado à entrada do `create` em `ctx.input_extra` e testes a mais em
  `ctx.extra_tests`), ou recusa com `{:error, msg}`. `ctx.options` traz as opções da linha de
  comando. Os testes a mais podem usar `create/1`, `input/0`, `opts/1` e `writer/0` (ator que lê e
  cria, definido pelo módulo de acesso).
  """
  @callback gen_context(Igniter.t(), map()) :: {Igniter.t(), map()} | {:error, String.t()}

  @doc """
  Regras do módulo que olham todos os resources de um domain: devolve os erros (`Spark.Error.DslError`).
  Roda no verifier `Hidra.Domain.Verifiers.ModuleRules` de todo domain com `Hidra.Domain`.
  """
  @callback verify_domain(map()) :: [Exception.t()]

  @doc "Perguntas que a IA faz antes de gerar uma parte de negócio (`Hidra.Questions`)."
  @callback questions() :: [map()]

  @doc "Checks Credo do módulo (ligados pelo plugin `Hidra.Credo` quando o módulo está carregado)."
  @callback credo_checks() :: [module()]

  @doc "O que o módulo acrescenta a uma action criada pelo `hidra.gen.action`, ou `{:error, msg}`."
  @callback gen_action(Igniter.t(), map()) :: Igniter.t() | {:error, String.t()}

  @optional_callbacks rules: 0,
                      generators: 0,
                      annotate_resource: 1,
                      annotate_action: 2,
                      problems: 1,
                      gen_resource: 2,
                      gen_context: 2,
                      verify_domain: 1,
                      credo_checks: 0,
                      questions: 0,
                      gen_action: 2
end
