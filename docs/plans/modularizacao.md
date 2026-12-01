# Plano — Hidra modular

## Resumo

- **Status:** concluído em 2026-12-01 (etapas 1 a 8).
- **Decidido por:** [ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md).
- **Objetivo:** um núcleo de lint e módulos opcionais (`hidra_accounts`, `hidra_rbac`,
  `hidra_admin`, `hidra_tenant`, `hidra_api`, `hidra_audit`), escolhidos no `mix hidra.new`. O
  núcleo existe para segurar a IA ao criar módulos novos: ela pergunta as escolhas ao usuário,
  usa os geradores, e o lint de estrutura acusa o que foge do padrão Ash.
- **Quando:** antes da fase 5 (o front também vira módulo).
- **Tipo de trabalho:** reorganização, não reescrita: a lógica e os testes existentes mudam de
  pacote.
- **Gate:** cada etapa termina com os testes de integração (projetos reais) passando e o
  `hidra.check` limpo, como nas fases anteriores.
- **Proibido sem aprovação:** publicar pacotes no Hex; quebrar um projeto já gerado sem caminho
  de migração.

Detalhes abaixo, só para quem vai executar o plano.

---

## Onde está cada parte hoje

| Módulo | Código atual (no pacote `hidra`) |
|---|---|
| núcleo | `Hidra.Check`, `Hidra.Credo`, `Hidra.Rules`, `Hidra.Domain` (regras de API), `hidra.check`, `hidra.explain`, `hidra.info`, `hidra.plan`, `hidra.gen` (catálogo), `hidra.gen.domain`, `hidra.gen.resource`, `hidra.gen.action`, `hidra.tidy`, `hidra.boundary.install`, `Hidra.Gen.*` |
| accounts | `Hidra.Dsl.Account`, `Hidra.Account.*` (perfil, `assign_role`, papel padrão), a parte de contas do `hidra.install` (AshAuthentication, Google, perfis) |
| rbac | `Hidra.Dsl.Permissions`, `Hidra.Access.*`, `Hidra.Resource`, `Hidra.Account.Validations.*` (escalada, papel em uso), `Role`, `Permission` e `Seeds` do `hidra.install`, `hidra.gen.permission`, regras `rbac/*` |
| admin | `hidra.admin.install`, `hidra.gen.admin`, `priv/templates/admin` |
| api | `hidra.openapi` e a etapa `openapi` do `hidra.check`, regras `api/*` de rota |
| audit | `hidra.gen.audit` |
| tenant | pacote `hidra_tenant` (etapa 5) |

## Etapas

1. **Regras por módulo no núcleo.** O núcleo passa a montar o catálogo de regras a partir dos
   módulos carregados (cada módulo declara as próprias regras e etapas do `hidra.check`). Ainda
   num pacote só; nada muda para o usuário.
   Feito (2026-11-29): `Hidra.Modules` (módulos e dependências), `config :hidra, :modules`
   (sem a config, todos ligados), campo `module` em cada regra (`rbac/*` do rbac; rotas JSON:API e
   contrato do api; o resto do núcleo), `hidra.explain --list` só com as regras ligadas (`--all`
   mostra todas) e a etapa `openapi` do `hidra.check` pulada sem o módulo api.
2. **Instaladores por módulo.** O `hidra.install` vira a composição de `hidra.accounts.install`,
   `hidra.rbac.install`, `hidra.admin.install`, `hidra.audit.install`, `hidra.api.install`, com as
   dependências entre eles. Admin e Boundary ficam opcionais. Ainda num pacote só.
   Feito (2026-11-29): `hidra.install --with accounts,rbac,admin,...` (sem a opção, o de antes:
   accounts e rbac, mais admin, api e audit quando o projeto já tem o que eles precisam), grava
   `config :hidra, modules`; `hidra.accounts.install` e `hidra.rbac.install`. No accounts sem rbac,
   o bloco `account` não tem papel (`role_resource` ficou opcional; `default_role` sem ele é erro
   de DSL) e os perfis usam policies Ash (o dono e o ator de sistema). O Boundary exporta só o que
   existe. Validado num projeto real com `--with accounts`. O Boundary continua sempre ligado (é
   do núcleo); torná-lo opcional fica para o `hidra.new --with`.
3. **`hidra.new --with`.** O `hidra.new` recebe a lista de módulos e resolve as dependências. Testes
   de integração para `accounts,api`, `accounts,rbac,admin,audit` e o conjunto completo.
   Feito (2026-11-29): `mix hidra.new --with` (padrão: todos), com a tabela de módulos no archive;
   cada módulo instala só as próprias dependências no `igniter.new`, o `hidra.openapi` só roda com
   `api`, e o `AGENTS.md`, o README e o checkpoint do projeto citam só os módulos instalados.
   Cenários com Docker: o conjunto completo e o serviço (`accounts,api`). O serviço revelou que,
   sem o AshAuthentication.Phoenix, os senders de email apontam para rotas que não existem: o
   `accounts` reescreve o link como `"#{MeuAppWeb.Endpoint.url()}/caminho"`, o caminho na
   aplicação que recebe o usuário (o front).
4. **Pacotes separados.** Em quatro partes: (1) contrato de módulo dentro do pacote atual, para o
   núcleo não depender de nenhum módulo; (2) extrair `hidra_accounts` e `hidra_rbac`; (3) extrair
   `hidra_admin`; (4) o `hidra.new` põe só os pacotes dos módulos escolhidos. `api` e `audit` (uma
   task cada, dependências já opcionais) ficam no pacote `hidra`, sem pacote próprio, e continuam
   opcionais pelo `--with` (decidido em 2026-11-29; ajusta a tabela da ADR 0021).
   Parte 1 feita (2026-11-29): `Hidra.Module` (behaviour) e as implementações `Hidra.Modules.*`;
   cada módulo declara regras, geradores, anotações do manifest, problemas e o que acrescenta ao
   `hidra.gen.resource`/`hidra.gen.action` (o rbac põe `Hidra.Resource`, permissões e o teste por
   permissão; sem rbac, policy Ash comum e teste por ator). O ator de sistema foi para o núcleo
   (`Hidra.Actor.system/0`); o papel no `User` passou a ser ligado por um transformer do rbac (o
   bloco `account` não mudou); `rbac/resource-authorized` virou `ash/resource-authorized`, do núcleo.
   Partes 2 e 3 feitas juntas (2026-11-29): o admin no núcleo criaria dependência circular de teste
   (núcleo → rbac → núcleo). Pacotes: `elixir/hidra` (núcleo, com `api` e `audit`),
   `elixir/hidra_accounts`, `elixir/hidra_rbac` (depende de accounts) e `elixir/hidra_admin`
   (depende de accounts e rbac), cada um com `mix.exs`, testes, `.credo.exs` e integrações próprios;
   o instalador foi dividido (`hidra.install` compõe os instaladores dos módulos e diz qual pacote
   falta). Parte 4: o `hidra.new` põe no projeto só os pacotes dos módulos escolhidos, com
   `override: true` (os pacotes se declaram por `path: "../hidra"`, que no projeto cai em
   `deps/hidra`). Os módulos mantêm os nomes `Hidra.*`; só o pacote dono mudou.
   Cada módulo vai para `elixir/hidra_<módulo>` com o próprio `mix.exs`,
   testes e versão; o `hidra.new` aponta cada dependência para o seu pacote. O núcleo não depende
   dos módulos.
5. **Tenant como módulo.** A fase 2b entra já como `hidra_tenant`, com as regras `tenant/*` e o
   teste de isolamento ([ADR 0022](../decisions/0022-tenant-declarado-em-ash-explicito.md)). Em
   três partes: (1) o pacote só com o núcleo; (2) tenant com accounts e rbac (`User` com
   `tenant_id`, tenant do ator no scope, papéis por tenant, regras restantes); (3) `hidra.new
   --with tenant`, cenário com Docker e documentação.
   Parte 1 feita (2026-11-30): `hidra_tenant` com o `Platform.Tenant` (`hidra.tenant.install`),
   `hidra.gen.resource --tenant`/`--global`, o teste de isolamento gerado e as regras
   `tenant/declared` e `tenant/global-needs-reason`. O núcleo ganhou `gen_context/2` e
   `verify_domain/1` no contrato de módulo, e o `hidra.gen.resource` passou a criar domain novo pelo
   `hidra.gen.domain` (antes o domain saía sem `Hidra.Domain`, e as regras de domain não rodavam).
   Na mesma parte, a unidade dentro do tenant (opcional): `hidra.tenant.install --units` e
   `hidra.gen.resource --tenant --unit`, com as policies e o teste de unidade gerados.
   Parte 2 feita (2026-11-30): com accounts e rbac, o `hidra.tenant.install` põe tenant na conta,
   nos perfis e nos papéis (`global? true` com as policies de tenant do ator), email único entre
   tenants, tenant obrigatório nos realms de tenant, papéis do sistema criados em cada tenant novo,
   o tenant da conta no scope e o admin oferecendo só papéis do tenant da conta; regra
   `tenant/global-needs-policy`. Integração com dois tenants num projeto real.
   Parte 3 feita (2026-11-30): `mix hidra.new --with ...,tenant` (pacote `hidra_tenant`, regra de
   tenant no `AGENTS.md`), cenário com Docker e Postgres (`hidra_new_tenant_integration_test`: o
   projeto, as unidades e um resource com unidade terminam passando no `hidra.check`) e as regras
   `tenant/identity-scoped`, `bypass-needs-policy`, `generic-action-policy`, `oban-lists-tenants`,
   `no-tenant-from-params` e `isolation-tested`. O contrato de módulo ganhou `credo_checks/0`.
6. **Lint de estrutura para módulos novos.** Família `struct/*` no núcleo, para o pedido "crie um
   blog" não terminar em código fora do padrão Ash:

   | Regra candidata | Acusa | Correção aponta |
   |---|---|---|
   | `struct/no-ecto-schema` | `use Ecto.Schema` no código do app | `mix hidra.gen.resource` |
   | `struct/no-repo-outside-ash` | `Repo.*`, `Ecto.Query` ou SQL cru fora do repo e das migrações | uma action e a code interface |
   | `struct/known-module-kind` | módulo de negócio que não é domain, resource, tipo, change, validation, preparation, calculation, reactor ou worker do AshOban (um "service" solto) | o gerador do tipo certo; exceção só com ADR |
   | `struct/resource-has-access-test` | resource sem o teste de acesso que o gerador cria | `mix hidra.gen.resource` |
   | `struct/domain-wired` | domain fora do `:ash_domains` ou das exports do Boundary | `mix hidra.gen.domain` |

   Limite: o lint confere a forma do resultado, não a origem. O hook do agente já roda o lint a
   cada arquivo editado, então o desvio aparece na hora.
   Feito (2026-11-30): as cinco regras como checks do Credo no núcleo, ligadas só em app Ash e no
   código de negócio ([spec 05](../spec/05-lint-e-check.md#lint-de-estrutura-struct)). A calibragem
   nos projetos do `hidra.new` achou o que o próprio Hidra gerava fora delas: o `Seeds` dos papéis
   (agora cita o ADR 0016) e os perfis de conta sem teste (o accounts gera o teste de acesso deles).
   A integração do núcleo planta um schema Ecto, `Ecto.Query` no negócio e um service solto, e o
   `hidra.check` acusa as três regras com o gerador na correção.
7. **Documentação.** Specs, regras de uso e ADRs revistas para o formato modular; README com o
   `--with`.
   Feito (2026-12-01): README da raiz com a tabela de módulos e o `--with`; READMEs de cada pacote;
   specs 00 (componentes por pacote), 01 (flags e comandos reais), 02, 06, 07 (o módulo no lugar
   do `--tenancy`), 08, 09 e 10 (módulo do Hidra e extensão do ecossistema); regras de uso por
   módulo; "Vigente hoje" nos ADRs 0006, 0009, 0012 e 0013; checkpoint reescrito como retrato.
8. **Perguntas antes de gerar (por último).** Ilustra o objetivo do lint; só entra depois de tudo.
   Catálogo de perguntas em formato de máquina
   (`mix hidra.new --questions --format json` ou parte do `hidra.gen --list`): cada pergunta com o
   texto para o usuário, as respostas possíveis e o módulo ou a flag que cada resposta liga. O
   `AGENTS.md` gerado e as regras de uso mandam a IA fazer essas perguntas quando o pedido for
   genérico, e só então montar o `hidra.new` ou o `hidra.plan`. Perguntas iniciais:

   | Pergunta | Liga |
   |---|---|
   | Vários clientes (empresas) usando o mesmo sistema, com dados separados? | `tenant` |
   | Precisa de área administrativa? Em LiveView ou numa API para um front? | `admin` (`liveview` ou `api`) |
   | Os usuários do produto (leitores, clientes) têm conta própria? | realm `product` em `accounts` |
   | Como entram: senha, Google? | `--auth` |
   | Outro sistema ou um front consome os dados por API? | `api` |
   | Precisa saber quem mudou o quê e quando? | `audit` |

   Feito (2026-12-01): `mix hidra.new --questions` (projeto: login, perfis de acesso, contas do
   produto, autenticação, admin, API, tenant, unidades, auditoria) e `mix hidra.gen --questions
   --format json` (parte de negócio, pelas perguntas de cada módulo, `Hidra.Module.questions/0`),
   com o efeito de cada resposta; testes de consistência contra os geradores e o `hidra.new`;
   `AGENTS.md` gerado e regras de uso mandando perguntar ([06](../spec/06-uso-por-ia.md#perguntas-antes-de-gerar)).

Começa pelas etapas 1 a 5 (módulos com `hidra.new --with`). O lint de estrutura (6) não depende
dos pacotes separados e pode vir antes se o uso real pedir; as perguntas (8) ficam por último.

## Dependências entre módulos

```
accounts ──► rbac ──► admin
   │
api, audit, tenant: só o núcleo
```

Pedir `admin` traz `accounts` e `rbac`; pedir `rbac` traz `accounts`.

## Caminho Ash puro (avaliado, não agendado)

Viabilidade avaliada em 2026-11-28: um módulo pode, no futuro, gerar código Ash puro no projeto
em vez de ser extensão, sem mudar a ADR 0021.

- O bloco `permissions` já compila para policies Ash comuns; se as regras `rbac/*`, o manifest e o
  `hidra.info` lerem as policies compiladas (`Ash.Policy.Info`) em vez do bloco, a mesma checagem
  vale para os dois modos e para projeto misto. É o primeiro passo, útil mesmo sem o modo puro.
- Um `hidra.eject <Resource>` escreveria por extenso as policies que o bloco gerou, resource por
  resource, com o teste de acesso provando a equivalência; o `User` (conta) é o mais trabalhoso.
- Custo: dois conjuntos de templates enquanto os dois modos convivem.
- Ganho: o app usa só a API pública do Ash; um Ash novo não quebra a compilação do app por causa
  do Hidra.

## Acompanhar versões do Ash

- Os testes de integração já criam projetos com as versões mais novas a cada rodada.
- A entrar: CI agendado (semanal) rodando o `hidra.new` de ponta a ponta, e a faixa de versões
  testadas declarada em cada pacote.
