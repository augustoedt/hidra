# ADR 0012 — Módulos são extensões Ash, de preferência as que já existem

- **Data:** 2026-11-26
- **Status:** aceita (especificação)

> **Vigente hoje:** o princípio "extensão do ecossistema primeiro, própria só para o que falta"
> vale para as extensões adotadas ([10](../spec/10-modulos.md)). O nome "módulo do Hidra" passou a
> designar os pacotes escolhidos com `--with` (`accounts`, `rbac`, `admin`, `api`, `audit`, `tenant`),
> pelo [ADR 0021](0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md). Extensão que não é
> módulo do Hidra entra pelo instalador dela (`mix igniter.install ash_oban`), não por `--with`.

## Contexto

Os sistemas precisam de módulos que se repetem: RBAC, arquivos em S3, histórico de alterações,
arquivamento, jobs, máquina de estado, dinheiro, criptografia de campo. O ecossistema Ash já tem
extensões para boa parte disso. Escrever uma versão própria duplica manutenção; usar a biblioteca
sem padrão faz cada projeto configurar de um jeito.

## Decisão

- Um módulo do Hidra é sempre uma **extensão Ash** (Spark DSL), ligada no resource ou no domain,
  nunca uma camada paralela ao Ash.
- **Extensão existente primeiro.** O Hidra adota a extensão do ecossistema quando ela existe e
  cobre o caso. O módulo do Hidra vira então só o instalador, o gerador e as regras sobre ela.
- **Extensão própria só para o que falta**, com o motivo no ADR do módulo. A primeira é a de
  permissões (`Hidra.Dsl.Permissions`, [02](../spec/02-rbac.md)).
- Cada módulo é instalado por uma flag ou um gerador (`--with storage`, `mix hidra.gen.storage`),
  nunca à mão.
- O catálogo de módulos, com a extensão escolhida e a maturidade dela, fica em
  [10](../spec/10-modulos.md).

## Consequências

- Uma extensão de terceiro pré-1.0 entra com versão fixada e um teste do Hidra cobrindo o uso que
  o Hidra faz dela; a atualização de versão roda esses testes.
- Se a extensão adotada for abandonada, o módulo do Hidra pode trocar a implementação mantendo o
  gerador e as regras.

## Como verificar

- Todo módulo listado em [10](../spec/10-modulos.md) tem instalador ou gerador e teste de
  instalação num projeto gerado.
