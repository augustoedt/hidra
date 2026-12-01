# Checkpoint — estado do Hidra

> **Atualizado em 2026-11-26.** Snapshot autoritativo. Ao retomar, comece por aqui e pelo
> [índice](../README.md).

## Onde estamos

- A especificação está em `docs/spec/` (00 a 10), com dezessete ADRs, o [roadmap](../plans/roadmap.md) e o
  [mapa da documentação do Ash](../referencias/ash.md).
- **As fases 1 e 2 estão implementadas** em `elixir/hidra`. O repositório é público em
  `github.com/augustoedt/hidra` (branch `main`).
  - Comandos: `mix hidra.check` (texto ou `--format json`, `--changed`, `--base`, `--only`, `--skip`),
    `mix hidra.explain <regra> | --list` e o hook `mix hidra.hook claude`.
  - Fase 1: Credo checks `ash/no-ash-in-web`, `ash/no-authorize-false-in-web` e
    `docs/no-silent-disable`, mais as `check/*` de cada etapa.
  - Fase 2: extensão `Hidra.Domain` com os seis verifiers `api/*`, Boundary
    (`boundary/forbidden-reference`, `check/boundary-config`) e `refs` em cada regra
    ([ADR 0013](../decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md)).
  - O catálogo único fica em `Hidra.Rules`; regras para agentes em `usage-rules.md` e `usage-rules/regras.md`.
  - Testes: 176, incluindo três módulos de integração (`mix test --include integration`, cerca de 5 min);
    o pacote passa no próprio `hidra.check`.
  - Instalação: dependência git para todos os ambientes, mais Boundary ([README do pacote](../../elixir/hidra/README.md)).
- Decisão de 2026-11-27 (guias Actors & Authorization e Policies), revista no mesmo dia: o `authorize :always` saiu, ficaram o ator de sistema e o bypass ([ADR 0016](../decisions/0016-authorize-always-e-ator-de-sistema.md)); `error_message` nas policies geradas; armadilha do cálculo `profile` no ADR 0015; testes do admin esperam `NotFound` em leitura.
- Decisão de 2026-11-27 (guias Generic Actions, Multi-Step e Reactor): módulo de integração = resource de generic actions com `permissions`, Reactor e AshOban, gerado por `hidra.gen.integration` ([10](../spec/10-modulos.md#módulos-de-integração-formato)); "qual ferramenta usar" no `usage-rules.md`; `tenant/manual-needs-adr` como opção da fase 2b.
- Decisão de 2026-11-27 (guias Code Interface, Preparations e Changes): botões da web em Elixir pelos helpers `can_*?` do Ash; regra nova `api/no-authorize-false-default`; `api/primary-read-plain` passa a contar preparations globais; changes do Hidra como módulos atômicos ([02](../spec/02-rbac.md), [03](../spec/03-api.md)).
- Decisão de 2026-11-27: contas com um `User` único e um perfil por realm; `--users` vira `--realms` ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md)).
- Decisão de 2026-11-27: `Ash.Scope` no lugar do helper próprio de tenant; bypass pela permissão reservada; `no-role-check` cobrindo atributos de papel; ordem dos plugs e `global? true` com policy na tenancy ([ADR 0014](../decisions/0014-ash-scope-no-lugar-de-helper-proprio.md)).
- Decisões de 2026-11-26:
  - regras de API numa extensão de domain e fronteira da web pelo Boundary; `hidra` em todos os ambientes ([ADR 0013](../decisions/0013-regras-de-api-em-extensao-de-domain-e-boundary.md));
  - geradores primeiro: o modelo escolhe geradores (catálogo e `hidra.plan`), os geradores escrevem o padrão ([ADR 0010](../decisions/0010-geradores-primeiro.md), [09](../spec/09-geradores.md));
  - a documentação do Ash na versão fixada é a fonte de cada peça, citada no código ([ADR 0011](../decisions/0011-documentacao-do-ash-como-fonte.md));
  - módulos são extensões Ash, adotando as existentes (S3 pelo `ash_storage`) ([ADR 0012](../decisions/0012-modulos-como-extensoes-ash.md), [10](../spec/10-modulos.md)).
- Decisões de 2026-11-25:
  - repositório e distribuição: o Hidra mora num monorepo (`elixir/`, `ts/`) e é distribuído via git com `sparse`
    ([ADR 0009](../decisions/0009-repositorio-monorepo-e-distribuicao-via-git.md));
  - app gerado: sempre um monorepo `api/` + `web/` ([ADR 0007](../decisions/0007-app-gerado-sempre-em-monorepo.md));
  - admin: os dois modos saem de templates gerados por `mix hidra.gen.admin` ([ADR 0008](../decisions/0008-admin-por-templates.md));
  - front: TypeScript estrito ([04](../spec/04-front-sveltekit.md#typescript));
  - multitenancy: opcional, por atributo ([ADR 0006](../decisions/0006-multitenancy-opcional-por-atributo.md));
  - IA como usuário principal ([ADR 0005](../decisions/0005-ia-como-usuario-principal.md)).
- O repositório é público: não citar projetos de terceiros, arquivos, caminhos locais nem conceitos de negócio de outros sistemas. Exemplos ficam no escopo do framework: usuários, papéis e permissões (`MeuApp.Accounts.User`, `MeuApp.Accounts.Role`).
- Nome: **Hidra**. Módulos `Hidra.*`, app `:hidra`, tasks `mix hidra.*`, pacotes `@hidra/*`. Nada é publicado no Hex nem no npm.

## Em andamento

Fase 4: parte 1 concluída (categoria `own` no bloco `permissions`, linhas juntadas por action em
OU); parte 2 concluída (`hidra.gen.domain`, `.resource`, `.action`, `.permission`,
`hidra.gen --list` e `hidra.plan`; pendências da parte em [09](../spec/09-geradores.md#estado-2026-11-27));
parte 3 concluída (`mix hidra.openapi` e a etapa `openapi` do `hidra.check`, [03](../spec/03-api.md#contrato-versionado));
parte 4 em andamento: shell do admin LiveView (`mix hidra.admin.install`,
[ADR 0018](../decisions/0018-admin-liveview-acesso-e-componentes.md)) e `mix hidra.gen.admin` prontos, com as telas de papéis e de contas e a auditoria
(`mix hidra.gen.audit`, histórico no detalhe). Parte 4 concluída.
Ajustes de nomes (2026-11-28): realms `backoffice` e `product` e termos do admin
([ADR 0019](../decisions/0019-nomes-de-realms-e-termos-do-admin.md)).
Parte 5 concluída: o `hidra.install` liga o Boundary (`mix hidra.boundary.install`, ADR 0013) e
o `mix hidra.new` (archive `elixir/hidra_new`) cria o monorepo com `api/`, que nasce passando no
`hidra.check` com Postgres ([ADR 0020](../decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md)).
**Fase 4 concluída.** Nova direção (2026-11-28): o Hidra vira núcleo de lint com módulos
opcionais ([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)).
Multitenancy (2b) ainda sem teste: o `Scope` repassa `current_tenant`, mas nada o preenche.

Fase 3 (usuários e permissões) concluída: `Hidra.Dsl.Permissions` com transformer de
policies (com `error_message`), `Info` e os verifiers `rbac/*`, `Hidra.Access.can?/2` e `Checks.Can`
([02](../spec/02-rbac.md)); `Hidra.Manifest` e `mix hidra.info` ([06](../spec/06-uso-por-ia.md)); `Hidra.Dsl.Account` com perfis por realm, ator de sistema, bypass reservado e conta suspensa sem acesso; `Hidra.Resource` e a regra `ash/resource-authorized`; `mix hidra.install` (contas com senha e Google, papéis, scope, plug e `on_mount`), validado num projeto gerado. As etapas seguintes estão no [roadmap](../plans/roadmap.md#fase-3--usuários-e-permissões-próxima).

## Próximo passo

1. Fase 4b: modularização ([plano](../plans/modularizacao.md), [ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)):
   etapas 1 (regras por módulo), 2 (`hidra.install --with`) e 3 (`hidra.new --with`) concluídas;
   etapa 4 (pacotes separados) concluída: `elixir/hidra` (núcleo), `hidra_accounts`, `hidra_rbac`,
   `hidra_admin`, cada um com testes e integrações próprios, e o `hidra.new` põe só os pacotes dos
   módulos escolhidos. Etapa 5 (tenant como módulo, `hidra_tenant`, ADR 0022) concluída: tenant, unidade,
   contas e papéis por tenant, regras `tenant/*` e cenário com Postgres. Etapa 6 (lint de estrutura
   `struct/*`) concluída. Próxima, a etapa 7 (documentação revista para o formato modular).
2. Fase 5: front SvelteKit, já como módulo.
3. Módulos de integração (5b) ficam para depois da fase 5.

## Questões em aberto

1. **Versões mínimas:** a fase 1 exige Elixir 1.18, por causa do módulo `JSON` nativo. Faltam
   definir as versões de Phoenix, Ash, SvelteKit e `sv`.
2. **Opções do `sv add` sem prompt:** a documentação de add-ons da comunidade não mostra como passar
   opções na linha de comando; confirmar na fase 5 ([09](../spec/09-geradores.md#add-ons-do-sv)).
3. **hey-api ou `ash_typescript`:** decidir na fase 5, depois de testar o `ash_typescript` em BFF.
4. **`ash_grant` no RBAC:** não adotado na fase 3 (o bloco `permissions` cobriu o caso); reavaliar só se o RBAC precisar de regras por atributo.

## Armadilhas conhecidas

- Cada pacote roda os próprios testes (`cd elixir/<pacote> && mix test`); fixtures de RBAC estão
  copiadas em `hidra_admin/test/support` (um pacote não enxerga o `test/support` de outro).
- Num projeto, as dependências do Hidra precisam de `override: true` (os pacotes se declaram por
  `path: "../hidra"`).
- O catálogo de regras é lido em tempo de compilação (checks do Credo): `Hidra.Modules.loaded/0`
  usa `Code.ensure_compiled/1`. Com `ensure_loaded?`, o Hidra compilado do zero como dependência
  de um projeto não acha as regras (no repositório do Hidra a compilação incremental esconde isso).
- Sem o AshAuthentication.Phoenix, os senders do AshAuthentication usam `~p` para rotas que não
  existem e a compilação estrita falha; o `hidra.install` (accounts) troca por
  `Endpoint.url() <> caminho`.
- O Credo (`TagTODO`) lê "Todos ..." no começo de um `@doc` ou comentário como tag TODO: em
  português, comece a frase de outro jeito.
- O gerador do Phoenix deixa `api/.git` vazio mesmo com `--no-git`; o `hidra.new` o apaga antes do
  git da raiz. A porta 5432 costuma estar ocupada na máquina: use `--db-port`.
- O Igniter não acrescenta dependência num `defp deps, do: [...]` de uma linha; fixtures de teste
  declaram `deps` em várias linhas, como o `mix new` e o `phx.new`.
- `changes` do AshPaperTrail tem chaves átomo no ETS e texto no Postgres; o atributo sensível
  aparece como `REDACTED` em toda versão.
- O `email` do AshAuthentication é `Ash.CiString`: em teste, `html =~ to_string(user.email)`.
- `can_<define>?` de action com `args` recebe os argumentos na posição: `can_assign_user_role?(scope, user, role_id)`.
- `use MeuAppWeb, :live_view` importa os `CoreComponents` (com `button` e `table`): componentes do
  admin entram por alias (`UI`), nunca por import.
- O Igniter move um módulo para o caminho que o nome dele indica; arquivo criado em outro lugar
  com `on_exists: :skip` é recriado na segunda rodada. Use `proper_location/2`.
- Com `test/support` no projeto, o Igniter acrescenta `elixirc_paths` ao `mix.exs` e quebra um
  `def project, do: [...]` de uma linha; nos fixtures, declare `elixirc_paths` como no Phoenix.
- Num gerador, o Igniter só tem no `rewrite` os arquivos que já abriu: ler o fonte de um módulo
  ainda não aberto devolve nada. `Hidra.Gen.Igniter.source/2` cai para o disco; sem isso, o
  segundo `hidra.plan apply` duplicava o primeiro `define`.
- `Igniter.add_issue` insere no começo da lista de issues.
- O Igniter reorganiza arquivos de teste pelo nome do módulo: `MeuApp.AccessTest` vai para
  `test/meu_app/access_test.exs`, mas `MeuApp.Access.Test` vai para `test/meu_app/access/_test.exs`.
- Com ETS, identity com `pre_check?` acrescenta um hook `before_action` e o update deixa de ser
  atômico: o gerador marca `require_atomic? false` só quando não há Postgres.

- O `defaults` do `Igniter.Mix.Task.Info` não preenche opção `:csv`; ausente, ela chega como `[]`.
- O `ash_authentication.install` não é idempotente (repete add-ons): o `hidra.install` só o compõe
  quando o `User` não existe.
- O `Ash.Domain.Igniter.add_resource_reference` acha o domain pela config carregada; sem ela
  (modo de teste), recria o domain. Registrar o resource só ao criá-lo.
- O AshAuthentication cria actions na compilação (`confirm`, `log_out_everywhere`,
  `sign_in_with_remember_me`) que não aparecem no fonte.
- O contexto do login do AshAuthentication não chega a um `manage_relationship` aninhado: o perfil
  é criado num `after_action` com o ator de sistema.
- Instalador do `Ash.Policy.Authorizer` tenta baixar um SAT solver; no `Igniter.Test`, o `mix.exs` do
  projeto de teste precisa já declarar um.

- O AshAuthentication 4.15.1 prende o `assent` na 0.2.13, com o CVE crítico EEF-CVE-2026-117656
  no login com Apple. Nenhum projeto gerado liga o Apple até o AshAuthentication aceitar o `assent`
  0.3.2+ ([ADR 0017](../decisions/0017-autenticacao-senha-e-google.md)).

- `authorize :always` no domain quebra o próprio Ash: as dependências de cálculo e cerca de 30
  chamadas internas usam `authorize?: false`, que esse modo transforma em `DomainRequiresAuthorization`
  (ADR 0016, revisão).
- Sem `export: [locals_without_parens: ...]` no `.formatter.exs`, o `mix format` põe parênteses na
  DSL de uma extensão própria. O Hidra exporta os da DSL dele.
- `Spark.Dsl.Transformer.add_entity/3` insere no começo da lista; o bypass entra por último para
  ficar em primeiro.

- Teste nunca usa `File.cd!`: muda o diretório da VM inteira e quebra, de forma intermitente
  (`enoent`), o carregamento dos outros arquivos de teste. Passar o diretório como argumento.

- O `Ash.Info.Manifest.JsonSerializer` não serializa o campo `custom`; o `Hidra.Manifest.to_json_map/1`
  acrescenta o `custom.hidra` no JSON.
- O manifest completo é quase todo `filter_capabilities` (36 KB de 37 KB num resource de dois campos).
  Para o agente, o `hidra.info --format json` devolve só o resumo; o completo fica em `--full`.

- Sem `config :ash, policies: [no_filter_static_forbidden_reads?: false]`, uma leitura que a policy
  nega estaticamente devolve `Forbidden` em vez de lista vazia, mesmo com `access_type :filter`.
- O `Ash.Resource.Builder` não tem helper para policies: montar com
  `Spark.Dsl.Transformer.build_entity(Ash.Policy.Authorizer, [:policies], :policy, ...)`.

- Erro de verifier do Spark vira **aviso** de compilação (o Spark o captura no `@after_verify`);
  só falha com `--warnings-as-errors`. Nos testes, chamar `verify/1` sobre `spark_dsl_config/0`
  de fixtures sem a extensão, em vez de definir módulos com erro.
- O Ash 3.38 exige `config :ash, default_string_length_count` e policies exigem um SAT solver
  (`picosat_elixir` ou `simple_sat`); o `hidra.new` precisa gerar os dois.
- O AshJsonApi 1.8 aceita `paginate?` na rota `index`, mas não o guarda na rota.
- Sem `default_fields`, o AshJsonApi responde só com atributos públicos; aggregates aparecem nas
  rotas em lote quando vêm do `default_fields` do resource.
- Depois de uma compilação abortada antes do Boundary rodar, a incremental seguinte pode não
  reemitir os avisos dele. Em caso de dúvida, `mix compile --force`.
- Dependência opcional referenciada no código gera aviso "undefined" ao compilar o `hidra` sem ela;
  usar `@compile {:no_warn_undefined, [...]}` no módulo.

- O Credo só analisa arquivos dentro do diretório de trabalho: passar a raiz de outro projeto,
  nunca `lib/` direto (analisa 0 arquivos sem avisar).
- `# credo:disable-for-this-file` esconde até os achados dos checks do Hidra. Por isso o
  `hidra.check` roda `docs/no-silent-disable` fora do Credo.
- Varrer comentários por linha confunde texto em strings e heredocs com comentário; usar
  `Code.string_to_quoted_with_comments/2`.
- No Elixir 1.18, `mix format --check-formatted` imprime o caminho absoluto com cor ANSI e um diff, não
  a lista `* arquivo`. O parser remove o ANSI e torna o caminho relativo.
- A biblioteca `ash_rbac` serve só como referência de transformer Spark ([ADR 0003](../decisions/0003-papeis-editaveis-e-catalogo-fixo.md)).
- Os nomes dos arquivos gerados pelo hey-api mudam entre versões; confirmar na versão fixada.
- A ordem dos transformers Spark quebra em updates do Ash; cada transformer precisa de teste próprio.
