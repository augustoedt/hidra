# ADR 0013 — Regras de API numa extensão de domain; fronteira da web pelo Boundary

- **Data:** 2026-11-26
- **Status:** aceita (implementada na fase 2)

> **Vigente hoje:** tudo. Com a modularização
> ([ADR 0021](0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)), o `Hidra.Domain` também
> roda as regras de domain dos módulos ligados (`Hidra.Module.verify_domain/1`, como
> `tenant/declared`), e o `Hidra.Resource` mora no pacote `hidra_rbac`.

## Contexto

As regras `api/*` ([03](../spec/03-api.md)) olham a DSL do Ash: rotas do AshJsonApi, actions,
aggregates, atributos e policies. Elas precisavam rodar na compilação, sem obrigar o projeto a
trocar o `use Ash.Resource` de cada resource (o `Hidra.Resource` só chega na fase 2b).

A regra "a web só depende dos domains" ([05](../spec/05-lint-e-check.md#fronteiras-boundary))
precisava de um verificador de dependências entre módulos.

## Decisão

- As regras de API ficam em `Hidra.Domain`, uma extensão Spark **de domain** só com verifiers:
  `use Ash.Domain, extensions: [AshJsonApi.Domain, Hidra.Domain]`. Uma linha por domain liga
  todas as regras para todos os resources dele.
- Verifiers do Spark rodam no `@after_verify`, depois da compilação, e por isso podem ler os
  resources do domain sem criar dependência de compilação (mesmo padrão dos verifiers do
  próprio AshJsonApi). O erro vira **aviso** de compilação; a etapa `compile` do `hidra.check`
  usa `--warnings-as-errors`, então o aviso falha o check.
- A fronteira da web usa o **Boundary**, com este desenho:
  - módulo raiz do app: `use Boundary, deps: [], exports: [Accounts, Access]` (os domains);
  - cada domain: `use Boundary, deps: [], exports: []` (sub-boundary; resources ficam internos);
  - módulo da web: `use Boundary, deps: [MeuApp], exports: [Endpoint]`.
  A web chama `MeuApp.Accounts.*` e não enxerga `MeuApp.Accounts.User` nem `MeuApp.Repo`.
  Formulários usam os `form_to_*` que a extensão `AshPhoenix` gera no domain.
- Em projeto com domains Ash (`:ash_domains` na config), o `hidra.check` exige o compilador
  `:boundary` (`check/boundary-config`).
- O `hidra` passa a ser dependência de todos os ambientes, porque `Hidra.Domain` aparece no
  `use Ash.Domain` e precisa existir ao compilar em prod. Isso antecipa o que o
  [ADR 0009](0009-repositorio-monorepo-e-distribuicao-via-git.md) previa para as fases 2b e 3.

## Consequências

- Adotar o Hidra num projeto existente acende os achados de uma vez; o projeto corrige ou
  registra exceção por ADR, nunca desliga a extensão.
- `%Resource{}` e `AshPhoenix.Form.for_create(Resource, ...)` na web passam a ser proibidos pelo
  Boundary; o caminho é a code interface.
- O AshJsonApi é dependência opcional do `hidra`: sem ele, as regras de rota não rodam.
- Depois de uma compilação abortada antes do Boundary rodar, a compilação incremental seguinte
  pode não reemitir os avisos dele para arquivos que não mudaram.

## Desdobramento (2026-11-28): o `hidra.install` liga o Boundary

O `mix hidra.boundary.install` (chamado pelo `hidra.install`) aplica o desenho num projeto Phoenix
real, e três ajustes vieram dele:

- o módulo raiz exporta, além dos domains, o `Scope` (usado no `on_mount`), o `Accounts.User` (o
  router do AshAuthentication.Phoenix referencia o resource) e o `Access.Permission` (a tela de
  perfis lista o catálogo);
- `MeuApp.Application` é fronteira de topo (`top_level?: true, deps: [MeuApp, MeuAppWeb]`), porque
  sobe o endpoint da web;
- os senders de email do AshAuthentication (`MeuApp.Accounts.User.Senders.*`) montam o link com as
  rotas da web: viram fronteira própria e não checada (`check: [in: false, out: false]`), em vez de
  um ciclo entre app e web;
- os domains ainda não são sub-boundaries: com o `User` exportado pela raiz, um sub-boundary em
  `Accounts` o esconderia do router. O `hidra.gen.domain` e o `hidra.gen.resource` acrescentam o
  domain novo às exports.

## Como verificar

- `test/hidra/domain_test.exs`: cada verifier acusa o fixture ruim e aceita o bom.
- `test/integration/hidra_check_ash_test.exs`: um projeto com Ash, AshJsonApi e Boundary passa
  limpo, e uma rota `index` sem paginação ou um `%Resource{}` na web viram achados com arquivo e
  linha.
