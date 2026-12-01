# ADR 0009 — O Hidra mora num monorepo e é distribuído via git

- **Data:** 2026-11-25
- **Status:** aceita

> **Vigente hoje:** o monorepo e a distribuição via git, com duas mudanças. Desde a fase 2 a
> dependência vale para todos os ambientes, sem `only: [:dev, :test], runtime: false`
> ([ADR 0013](0013-regras-de-api-em-extensao-de-domain-e-boundary.md)). Desde a modularização há um
> pacote por módulo (`elixir/hidra`, `hidra_accounts`, `hidra_rbac`, `hidra_admin`, `hidra_tenant`),
> cada um com `sparse` próprio e `override: true` no projeto
> ([ADR 0021](0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)).

## Contexto

O Hidra tem pacotes Elixir (`hidra`, `hidra_new`) e pacotes TypeScript (`@hidra/sveltekit`,
`@hidra/eslint-plugin`) que mudam juntos: uma regra nova costuma ter lado back e lado front, e o
template do front depende do contrato gerado pelo back. A pergunta era se cada pacote teria
repositório próprio e se a distribuição seria por git ou por um Hex privado.

## Decisão

- Um repositório só, com `elixir/` e `ts/` na raiz, ao lado de `docs/`.
- Distribuição via git. Os projetos dependem com `sparse`:

  ```elixir
  {:hidra, git: "<url>", sparse: "elixir/hidra"}
  ```

- Releases são tags git (`v0.1.0`); o projeto fixa a tag ou o commit no `mix.exs`.
- Nada é publicado no Hex nem no npm por enquanto. Os pacotes TS entram com o mesmo mecanismo
  (dependência git ou workspace) na fase 5.

## Consequências

- Uma mudança de regra com lado back e front entra num commit só, como no app gerado ([ADR 0007](0007-app-gerado-sempre-em-monorepo.md)).
- O `mix.lock` do projeto registra o commit; atualizar o Hidra é trocar a tag.
- Na fase 1, enquanto `hidra` era só ferramenta de verificação, a dependência era `only: [:dev, :test]`.
  Substituído na fase 2: o `Hidra.Domain` entra no `use Ash.Domain` e precisa existir em todos os
  ambientes ([ADR 0013](0013-regras-de-api-em-extensao-de-domain-e-boundary.md)).

## Como verificar

- `git ls-files` no repositório do Hidra só tem `docs/`, `elixir/`, `ts/` e os arquivos da raiz.
- Um projeto Phoenix compila com a dependência `git:` + `sparse:` apontando para a tag.
