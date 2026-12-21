# Checkpoint — estado do Hidra

> **Atualizado em 2026-12-01.** Snapshot autoritativo. Ao retomar, comece por aqui e pelo
> [índice](../README.md). Decisões e o motivo de cada uma estão nos ADRs (lista no índice); o
> histórico de execução fica no Git e no [plano de modularização](../plans/modularizacao.md).

## Onde estamos

- **Backend pronto (fases 1 a 4) e modularizado (fase 4b concluída, etapas 1 a 8).** Repositório público em
  `github.com/augustoedt/hidra` (branch `main`); nada publicado no Hex nem no npm.
- **Pacotes** ([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)):

  | Pacote | Conteúdo |
  |---|---|
  | `elixir/hidra` | núcleo: `hidra.check`, Credo (`ash/*`, `docs/*`, `struct/*`), `Hidra.Domain` (`api/*` e regras de domain dos módulos), Boundary, geradores, `hidra.plan`, `hidra.install`; módulos `api` e `audit` |
  | `elixir/hidra_accounts` | módulo accounts: `User` único, realms, perfis ([ADR 0015](../decisions/0015-usuario-unico-com-perfil-por-realm.md), [0017](../decisions/0017-autenticacao-senha-e-google.md)) |
  | `elixir/hidra_rbac` | módulo rbac: `Hidra.Resource`, bloco `permissions`, `Hidra.Access`, regras `rbac/*` ([02](../spec/02-rbac.md)) |
  | `elixir/hidra_admin` | módulo admin: templates LiveView ([08](../spec/08-admin.md), [ADR 0018](../decisions/0018-admin-liveview-acesso-e-componentes.md)) |
  | `elixir/hidra_tenant` | módulo tenant: multitenancy do Ash, unidade, regras `tenant/*` ([07](../spec/07-multitenancy.md), [ADR 0022](../decisions/0022-tenant-declarado-em-ash-explicito.md)) |
  | `elixir/hidra_new` | archive do `mix hidra.new --with ...` ([ADR 0020](../decisions/0020-hidra-new-e-codigo-gerado-no-credo-estrito.md)) |

- **Contrato de módulo** (`Hidra.Module`): regras, geradores, anotação do manifest, problemas,
  `gen_context`/`gen_resource`/`gen_action` (o que acrescenta aos geradores do núcleo),
  `verify_domain` e `credo_checks`. O núcleo não depende de nenhum módulo.
- **Verificação:** cada pacote tem testes e integrações em projetos reais
  (`mix test --include integration`); o `hidra_new` tem três cenários com Docker e Postgres
  (completo, serviço `accounts,api` e multitenant), que terminam passando no `hidra.check`.
- O repositório é público: não citar projetos de terceiros, arquivos, caminhos locais nem conceitos
  de negócio de outros sistemas. Exemplos ficam no escopo do framework (`MeuApp.Accounts.User`,
  `MeuApp.Blog.Post`).

## Em andamento

Nada pela metade. Último concluído (2026-12-02): o módulo `typescript` (cliente TypeScript pelo
`ash_typescript`, ADR 0024), validado de ponta a ponta. Antes (2026-12-01): etapa 8, perguntas antes de gerar
([06](../spec/06-uso-por-ia.md#perguntas-antes-de-gerar)), e a API utilizável
([ADR 0023](../decisions/0023-api-utilizavel-rotas-geradas-e-login-com-token.md)):
`hidra.gen.resource --api` e login pela API com token, validados no cenário "serviço" e de ponta a
ponta (token → permissão) num projeto completo.

## Próximo passo

1. Módulos de integração (5b). Parte 1 feita (2026-12-06): `mix hidra.gen.integration` (resource só
   de generic actions, `--permission`/`--public`, `--reactor` com passo e `undo`, `define`, teste),
   validado nos testes de integração do rbac e do accounts. Parte 2 feita: módulo `ratelimit`
   ([10](../spec/10-modulos.md#limite-de-chamadas-ash_rate_limiter)). Parte 3 feita: módulo
   `storage` e `hidra.gen.attachment` ([10](../spec/10-modulos.md#arquivos-e-s3-ash_storage)),
   com o `ash_storage` do GitHub fixado num commit (não está no Hex; trocar o `@ref` junto com os
   testes quando sair a versão). Fase 5b concluída. Fase 6: a skill `hidra` no repositório
   (`skills/hidra`), não nas skills pessoais do usuário, que não têm relação com o Hidra. A fase 5 (front gerado, [plano](../plans/front.md),
   [ADR 0025](../decisions/0025-modos-de-front-e-base-visual.md)) foi concluída em 2026-12-06:
   sessão e CORS, `mix hidra.gen.web` nos dois modos e nas três bases, o front no `hidra.new`
   (`--front-mode`, `--ui`), testes Vitest e Playwright gerados e a prova com Docker dos dois modos
   no navegador. Fica para depois do 5b: tradução (Paraglide), o admin em Svelte e pacotes npm
   próprios.
2. Sessão nos sockets: publicada na v0.1.1 (2026-12-21; [changelog](../CHANGELOG.md),
   [plano](../plans/sessao-socket.md)). Fora dela, com plano próprio se for preciso: derrubar na
   hora todas as sessões de uma conta e o teste ponta a ponta do `session_expired` por suspensão.
3. Pendente, não iniciado: saída do Hidra (`mix hidra.eject`), para o projeto deixar de depender
   dos pacotes ([plano](../plans/eject.md)).
4. Pendência pequena: a conta com unidade (`belongs_to :unit` no `User`) não confere se a unidade
   é do tenant da conta (mesma validação dos resources com unidade).

## Questões em aberto

1. **Versões mínimas:** a fase 1 exige Elixir 1.18, por causa do módulo `JSON` nativo. Faltam
   definir as versões de Phoenix, Ash, SvelteKit e `sv`.
2. **Opções do `sv add` sem prompt:** a documentação de add-ons da comunidade não mostra como passar
   opções na linha de comando; confirmar na fase 5 ([09](../spec/09-geradores.md#add-ons-do-sv)).
3. **Cliente TypeScript:** decidido (ADR 0024) e implementado como o módulo `typescript`.
4. **`ash_grant` no RBAC:** não adotado na fase 3 (o bloco `permissions` cobriu o caso); reavaliar só se o RBAC precisar de regras por atributo.

## Armadilhas conhecidas

- Ordem das policies do `permissions` (rbac): o bypass das permissões reservadas primeiro, depois
  as policies escritas no resource até o último bypass delas, depois as geradas. Um bypass só
  dispensa o que vem depois: com as geradas antes, o AshAuthentication 4.15.3 (que lê o usuário
  sem ator no login OAuth2) recusava o segundo login com Google.
- Channels são código da web: as regras da web valem para eles. Uma análise (2026-12-09) mostrou
  que `Repo`, `Ash.*` e `authorize?: false` num `handle_in` já eram acusados, e que eventos
  próprios corretos passam; faltavam o ator de sistema na web e o ator montado do payload, agora
  `ash/no-system-actor-in-web` e `ash/actor-from-session`. Lógica de negócio dentro do `handle_in`
  continua sem checagem automática (só a regra de uso).
- Sessão do socket (v0.1.1): `Hidra.Account.SocketSession` revalida a cada
  comando e o logout fecha o socket; a regra `accounts/channel-revalidates` (Credo, só com o
  `accounts` ligado) cobra a revalidação em todo `handle_in/3` de Channel. É heurística: confere
  que a chamada existe (no `handle_in` ou numa função do módulo), não a ordem nem o uso do retorno.
- Layouts do `hidra.new` (ADR 0026): `monorepo` (padrão, Phoenix em `api/`) e `single` (Phoenix na
  raiz, front em `web/` dentro dele). Os comandos e caminhos gerados vêm do layout
  (`HidraNew.Templates.cd/1` e `at/2`); o `hidra.gen.web` escolhe `../web` só quando roda numa
  pasta `api/`. Com o módulo typescript, o `hidra.new` roda o `ash_typescript.codegen` mesmo sem
  front (`priv/typescript/`); `mix hidra.typescript.output` aponta o destino para outro repositório.
- O catálogo de geradores (`mix hidra.gen --list`, `hidra.plan`) filtra pelos módulos ligados no
  projeto (`Hidra.Modules.enabled/1`); antes listava os de todos os módulos carregados (o `audit`,
  e depois `ratelimit` e `storage`, que vivem no pacote núcleo, apareciam desligados).
- Não editar os pacotes enquanto um cenário com Docker roda: ele compila o Hidra por path no meio
  da execução e pega o código pela metade.
- Regras de verifier do Hidra saem como aviso de compilação; o `hidra.check` as trata como erro
  (`--warnings-as-errors`). O `hammer` é dependência opcional do `ash_rate_limiter`: sem declarar,
  `use Hammer` não compila. O `Igniter.Project.Application.add_new_child` só reconhece a
  `Application` no formato `children = [...]`.
- O `tsconfig.json` do `sv` lista o que entra na checagem de tipos: sem `"e2e"`, o ESLint com tipos
  falha nos testes do Playwright (o gerador acrescenta). Os add-ons do `sv` criam exemplos
  (`vitest-examples/`, `page.svelte.e2e.ts`) que o gerador remove enquanto intocados.
- Servidor em segundo plano num teste Elixir: `System.cmd("sh", ["-c", "cmd > log &"])` trava se
  o subshell segurar a saída; use `(cd X && exec env ... cmd) > log 2>&1 < /dev/null &`.
- Revisão do front de 2026-12-04 (quatro achados, reais e corrigidos): logout ignorava a falha da
  revogação; API fora do ar apagava a sessão; socket com token velho, conexão duplicada e timeout
  sem resposta; `localStorage` bloqueado sem o fallback em memória. Cobertos por testes Vitest
  gerados no front.
- `Response` com status 204 não aceita corpo (nem string vazia): o `fetch` falso dos testes usa
  `null`. A regra `svelte/no-navigation-without-resolve` não aceita `goto` com query colada no
  `resolve()`: o aviso de logout no `public` vai pelo estado da navegação.
- Revisão externa de 2026-12-04 (cinco achados, todos reais e corrigidos): Google recriava o
  perfil e falhava no segundo login; o LiveView não via a suspensão; sem o rbac a suspensão não
  valia (agora regra `accounts/active-only-subject` no `get_by_subject`); gestor criava papel
  `built_in?` (agora só a action `seed`); unidade de outro tenant era aceita (validação e chave
  composta). Projetos gerados antes precisam de ajuste à mão no `Role` (action `seed`) e nos
  resources com unidade (validação, `references`, identity no `Unit`); o do `get_by_subject` o
  verifier aponta.
- `adapter-bun` só faz o build com `bun --bun vite build`; o gerador troca o script `build` no `bff`.
- daisyUI 5 liga os temas prontos, e o escuro ganha do tema do app num sistema em modo escuro: o
  `layout.css` gerado usa `themes: false`.
- `shadcn-svelte init` (1.8) pergunta no terminal mesmo com `--preset`, e entrada por pipe não
  responde: o gerador escreve o que o `init` escreveria e só roda o `add --yes`.
- `mix ash.setup` não roda o `priv/repo/seeds.exs` (só o alias `mix setup` roda); o `hidra.new` roda
  o seed numa etapa própria.
- SvelteKit 3 (do `sv@1.7.1`): env por `src/env.ts` + `$app/env/private`, `Handle` em
  `@sveltejs/kit/hooks`, `dev` em `$app/env`, imports `#lib/...js` e `resolve()` com id de rota
  (`'/(app)'`). Templates no formato antigo quebram o `svelte-check`.
- Tailwind 4.3 + Vite 8 no dev server: classes de arquivo criado depois que o servidor subiu não
  chegam ao navegador (reproduzido num `sv create` puro). O `hidra.gen.web` põe `@source '../';` no
  `layout.css`, que resolve.
- `Hidra.Gen.Install.module_source/2` precisa cair para o disco: um instalador que lê um arquivo
  que o Igniter ainda não abriu (o endpoint, no CORS) recebia vazio e pulava a edição sem aviso.
- O Ash não aceita policy de filtro (`expr(...)`) na criação: a regra "só no próprio tenant ou
  unidade" usa um check simples no create (`Hidra.Tenancy.Checks.ActorTenant`, `ActorUnit`) e o
  filtro na leitura, alteração e exclusão.
- As validações rodam antes de o Ash copiar o tenant da chamada (`tenant:`) para o atributo:
  validação de tenant olha também `changeset.tenant` (`TenantRequired`).
- O filtro de tenant do Ash compara igualdade: com `global? true` e um tenant na leitura, registros
  sem tenant não aparecem. Por isso os papéis do sistema dos realms de tenant são criados por tenant.
- A ordem alfabética dos aliases do Credo depende do nome do app: aliases de fora do app ficam num
  grupo próprio nos templates (com "meu_app" a ordem batia por sorte; com "saas", não).
- As regras `struct/*` valem só na pasta `lib/<app>/` do app do `mix.exs` e com `ash_domains` na
  config: uma biblioteca com config de teste (como o `hidra_rbac`) não é app.
- Só um projeto gerado do zero pelo `hidra.new` mostra certos erros do código gerado (Credo
  estrito com outro nome de app, testes do admin com tenant): mudança em gerador ou template roda
  os cenários com Docker.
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
