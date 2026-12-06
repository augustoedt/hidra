# ADR 0026 — `--layout single`: o projeto pode nascer sem monorepo

- **Data:** 2026-12-06
- **Status:** aceita (especificação; implementação logo depois)
- **Substitui em parte:** [ADR 0007](0007-app-gerado-sempre-em-monorepo.md) ("não há flag para
  repositórios separados"). O monorepo continua o padrão.

## Contexto

O ADR 0007 fez do monorepo a única forma de criar um projeto: o backend sempre em `api/`, ao
lado de `web/`, de `AGENTS.md`, `docs/` e `docker-compose.yml`. Dois casos reais ficam de fora:

- **projeto só de API** (serviço para apps de terceiros, para outro front, para integração):
  a pasta `api/` dentro de um repositório que nunca terá `web/` é só um nível a mais, e quem
  publica a API como serviço espera o `mix.exs` na raiz;
- **times que mantêm API e front em repositórios separados** (deploy, permissões ou pessoas
  diferentes). Esse caminho já funciona pelo `mix hidra.install` num projeto Phoenix criado à
  parte, mas sem o que o `hidra.new` entrega: o Postgres no Docker, o `AGENTS.md`, o `docs/`,
  o seed e o `hidra.check` rodado no fim.

O núcleo do Hidra já é independente do monorepo: o `hidra.install`, os geradores, as regras e o
`hidra.check` funcionam em qualquer projeto Phoenix + Ash, e o `hidra.check` já procura o front
em `../web` e em `web/`. A estrutura de monorepo vive só no `hidra.new` e em dois padrões de
caminho (`hidra.gen.web` e os textos gerados).

## Decisão

- O `mix hidra.new` aceita `--layout monorepo|single`. Padrão: `monorepo` (o ADR 0007 continua
  valendo para ele).
- **`single`:** o Phoenix nasce na raiz do projeto (`meu_app/mix.exs`). O `AGENTS.md`, o `docs/`
  e o `docker-compose.yml` ficam na mesma raiz, junto do `mix.exs`; o `README.md` e o
  `.gitignore` do Phoenix são completados, não substituídos. O setup é o mesmo do monorepo
  (Postgres, `ash.setup`, seed, `hidra.check`).
- **Front no `single`:** o padrão do `--front-mode` é `none`, porque o caso típico é a API
  sozinha. Com `bff` ou `public`, o front nasce em `meu_app/web/`, dentro do projeto. Para um
  repositório separado, `mix hidra.gen.web --path ../meu-front` continua valendo.
- O caminho padrão do `hidra.gen.web` passa a vir do layout: `../web` quando o projeto Phoenix
  está numa pasta `api/` (monorepo), `web/` nos outros casos.
- Os textos gerados (`AGENTS.md`, `README.md`, `next` do resultado) dizem os comandos do layout
  escolhido (`cd api && ...` ou só `...`).
- Gerar o front sem nenhum backend Hidra continua fora: os templates vivem no pacote Elixir.

## Consequências

- Um projeto só de API nasce como o usuário espera publicá-lo, com tudo o que o `hidra.new`
  entrega.
- No `single` com front em `web/`, o `web/` fica dentro do projeto Phoenix: o `.gitignore` e o
  formatter do Phoenix não podem varrê-lo (o `web/` tem os dele), e o deploy aponta o serviço do
  front para `web/`.
- Dois layouts para testar: o cenário com Docker do layout `single` entra ao lado dos atuais.

## Como verificar

- Testes do `hidra.new`: com `--layout single`, o `igniter.new` roda na raiz do projeto, os
  arquivos da raiz ficam junto do `mix.exs`, o front padrão é `none` e os comandos de `next` não
  têm `cd api`.
- Cenário com Docker `--layout single`: o projeto nasce passando no `hidra.check`, e com
  `--front-mode bff` o `web/` dentro do projeto também passa (o `hidra.check` roda o check, o
  lint e os testes dele).
