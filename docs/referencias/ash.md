# Mapa da documentação do Ash

Decidido por [ADR 0011](../decisions/0011-documentacao-do-ash-como-fonte.md): toda peça do Hidra
cita a página do Ash em que se apoia, na versão fixada. Este arquivo diz onde consultar e quais
páginas cada área do Hidra precisa dominar.

## Como consultar

1. **Local, na versão fixada (preferido):** a documentação vem nos pacotes, em
   `deps/<pacote>/documentation/` (`topics/`, `how-to/`, `dsls/`). É a versão que o projeto usa.
2. **Busca:** `mix usage_rules.search_docs "termo" -p ash -p ash_postgres ...`.
3. **Regras para agentes:** `deps/<pacote>/usage-rules.md`, sincronizadas no `AGENTS.md` pelo
   `usage_rules`.
4. **Online:** `https://hexdocs.pm/<pacote>/<versão>/` e o `llms.txt` de cada pacote. Sempre com
   a versão na URL.
5. **Front:** `https://svelte.dev/llms.txt` e os `llms.txt` por seção (Svelte, SvelteKit, `sv`).

Antes de escrever uma regra, gerador ou template, ler as páginas da linha correspondente abaixo e
citá-las no `@moduledoc` ou no campo da regra.

## Páginas por área do Hidra

| Área do Hidra | Ash (topics, how-to, DSL) | Extensões |
|---|---|---|
| Geradores ([09](../spec/09-geradores.md)) | Development → Generators, Project Structure; Writing Extensions; Advanced → Code Generation (`Ash.Info.Manifest`, `mix ash.manifest.dump`) | Igniter (readme, writing generators); `sv` (CLI, community add-ons) |
| Resources e domains | Resources → Domains, Attributes, Relationships, Identities, Code Interfaces, Calculations, Aggregates, Embedded Resources; DSL Ash.Resource e Ash.Domain | ash_postgres (migrations, check constraints, foreign keys, custom indexes) |
| Actions e módulos de integração ([10](../spec/10-modulos.md#módulos-de-integração-formato)) | Actions → todas (read, create, update, destroy, generic, manual); Advanced → Multi-step Actions, Reactor | ash_oban, reactor |
| Changes, validations, preparations | Resources → Changes, Validations, Preparations | — |
| Autorização e RBAC ([02](../spec/02-rbac.md)) | Security → Actors & Authorization, Policies, Sensitive Data; how-to Authorize Access to Resources; DSL Ash.Policy.Authorizer; Advanced → Writing Extensions, Code Generation | ash_authentication, ash_authentication_phoenix |
| Regras de lint ([05](../spec/05-lint-e-check.md)) | Development → Error Handling, Testing; Design Principles; Advanced → Writing Extensions | Credo (escrita de checks); Spark (`Spark.Dsl.Verifier`, `Spark.Test`); Boundary (README, `Boundary`) |
| API ([03](../spec/03-api.md)) | Reference → Expressions | ash_json_api (rotas, OpenAPI, erros) |
| Multitenancy ([07](../spec/07-multitenancy.md)) | Advanced → Multitenancy | ash_postgres (multitenancy), ash_oban (`list_tenants`) |
| Admin ([08](../spec/08-admin.md)) | Code Interfaces | ash_phoenix (AshPhoenix.Form), ash_paper_trail |
| Front ([04](../spec/04-front-sveltekit.md)) | — | ash_json_api (OpenAPI); ash_typescript (em avaliação) |
| Notificações e tempo real | Resources → Notifiers, Signals; DSL Ash.Notifier.PubSub | ash_phoenix |
| Módulos ([10](../spec/10-modulos.md)) | Writing Extensions | ash_storage, ash_oban, ash_state_machine, ash_archival, ash_cloak, ash_money, ash_events, ash_ai |
| Testes gerados | Development → Testing; how-to Test Resources | — |
| Concorrência e integrações | how-to Prevent Concurrent Writes, Wrap External APIs; Advanced → Timeouts | — |

## Avaliado e fora por ora

- **Temporal Resources** (`topics/advanced/temporal-resources.md`): experimental, exige
  PostgreSQL 18; o histórico de papéis fica no PaperTrail. Se um dia entrar, o `load_role` do
  `Hidra.Access` precisa carregar o ator na mesma data da consulta: o Ash usa os atributos do ator
  como estão no struct, não "as of".

## Ao subir a versão do Ash na matriz

1. Ler o changelog de cada pacote da matriz.
2. Reler as páginas citadas pelas peças afetadas.
3. Rodar os testes de todos os geradores e regras contra a versão nova.
