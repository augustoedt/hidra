# 10 — Módulos e extensões

"Módulo" tem dois sentidos no Hidra:

- **Módulos do Hidra** ([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)):
  `accounts`, `rbac`, `admin`, `api`, `audit` e `tenant`, escolhidos com `--with` no `hidra.new` e no
  `hidra.install`. Cada um é um pacote (ou parte do núcleo) que implementa `Hidra.Module`: regras,
  geradores, instalador e o que acrescenta aos geradores do núcleo. Lista e dependências no
  [README](../../README.md#módulos) e em [01](01-cli-e-templates.md#flags).
- **Extensões do ecossistema Ash** ([ADR 0012](../decisions/0012-modulos-como-extensoes-ash.md)),
  o catálogo abaixo: o que o projeto adota de terceiros e o que o Hidra acrescenta a cada uma. A
  extensão do ecossistema vem primeiro; o Hidra escreve extensão própria só para o que falta.
  Fora dos módulos do Hidra, uma extensão entra pelo instalador dela (`mix igniter.install ash_oban`).

Versões e maturidade abaixo foram conferidas em 2026-11-26 e mudam; a versão usada é sempre a da
matriz do pacote `hidra`.

## Catálogo

| Módulo | Extensão | Situação | O que o Hidra acrescenta |
|---|---|---|---|
| Autenticação | `ash_authentication`, `ash_authentication_phoenix` | Módulo `accounts` (e `admin`) | Contas por realm, sessão relida por requisição ([02](02-rbac.md)) |
| Permissões | `Hidra.Dsl.Permissions` (própria) | Módulo `rbac` | Catálogo fixo, papéis no banco ([ADR 0003](../decisions/0003-papeis-editaveis-e-catalogo-fixo.md)) |
| Multitenancy | multitenancy por atributo do próprio Ash | Módulo `tenant` | Declaração de cada resource, isolamento testado, regras `tenant/*` ([07](07-multitenancy.md)) |
| Histórico | `ash_paper_trail` | Módulo `audit` | Aba de histórico no admin |
| API | `ash_json_api` | Módulo `api` | Regras `api/*`, contrato `openapi.json` ([03](03-api.md)) |
| Arquivos e S3 | `ash_storage` (ash-project, 0.1.x) | A adotar | `--with storage`, `hidra.gen.attachment`, config do serviço por ambiente, upload no admin e no front |
| Jobs | `ash_oban` | Por instalador próprio | Regra `tenant/oban-lists-tenants` |
| Máquina de estado | `ash_state_machine` | Opcional | Gerador de transição com permissão |
| Eventos | `ash_events` | Opcional | — |
| Arquivamento | `ash_archival` | A avaliar | Destroy vira arquivamento nos resources marcados |
| Criptografia de campo | `ash_cloak` | A avaliar | — |
| Dinheiro | `ash_money`, `ash_double_entry` | A avaliar | — |
| IA | `ash_ai` | Por instalador próprio | — |
| Cliente TypeScript | `ash_typescript` | A avaliar na fase 5 | Ver abaixo |

## Módulos de integração: formato

Um módulo de integração (fase 5b) é a forma de incorporar qualquer lógica ao projeto, inclusive
chamadas a serviços externos. Ele usa só peças do Ash (guias Generic Actions, Multi-Step Actions e
Reactor):

- **Um resource sem data layer, só com generic actions.** Cada operação é uma `action :nome,
  :tipo_de_retorno` com argumentos tipados. O resource tem o bloco `permissions`, então cada
  operação exige uma permissão ou é `public`, e a regra `rbac/every-action-covered` vale igual.
- **Code interface no domain**, para a web chamar `MeuApp.Integracoes.enviar_x(..., scope: scope)`,
  e rota JSON:API quando o front precisa da operação.
- **`transaction? true`** quando a operação altera mais de um resource do projeto.
- **Reactor dentro da generic action** (`run reactor(MeuApp.Integracoes.Reactors.X)`) quando a
  operação tem vários passos e precisa desfazer o que já fez em serviços externos se um passo falhar.
- **AshOban** quando o trabalho precisa ser durável (fila, retentativa, agendamento).
- Erro do serviço externo vira erro de validação legível (`api/provider-errors-as-validation`,
  [03](03-api.md)).

O gerador `hidra.gen.integration Integracoes.Nome --actions a,b --permission p` cria o resource,
as generic actions (`action :a, :map` com o argumento `input`, devolvendo o próprio `input`), o
bloco `permissions` (ou `--public`; sem o rbac, policy que exige ator), o `define :a_<singular>` no
domain e o teste (quem pode chama, quem não pode é recusado). Com `--reactor`, cada action roda
`run reactor(<Resource>.<Action>Reactor)`, um Reactor com um passo e o `undo` dele. O projeto
escreve só o corpo de cada `run` (ou os passos do Reactor). Implementado na fase 5b, parte 1
(2026-12-06), validado nos testes de integração do rbac (as três variantes) e do accounts (sem
rbac). AshOban fica como orientação: a action é o que o job chama.

## Permissões: por que uma extensão própria

| Opção | Modelo | Por que não basta sozinha |
|---|---|---|
| `ash_rbac` | Papéis declarados no código, por resource | Criar papel exige deploy; o Hidra quer papéis no banco |
| `ash_grant` (0.22, um mantenedor, descrita pelo autor como prova de conceito) | Strings de permissão `resource:instancia:acao:escopo`, escopos como `expr`, deny vence; papéis ficam a cargo de um resolver | Não gerencia papéis; é a parte que o Hidra precisa |

Resultado da fase 3: o `Hidra.Access` manteve o avaliador próprio; o bloco `permissions` cobriu o
caso sem o `ash_grant`. Reavaliar só se o RBAC precisar de regras por atributo do registro.

## Arquivos e S3: `ash_storage`

Extensão oficial do ash-project: resources de blob e attachment, `has_one_attached` e
`has_many_attached` no bloco `storage`, serviços `Disk`, `Test`, `S3` (via `req_s3`), `AzureBlob`
e `Mirror`. Está em 0.1.x: entra com versão fixada e teste do Hidra cobrindo attach, download e
purge. O módulo do Hidra configura `Disk` em dev, `Test` nos testes e `S3` em produção, lendo o
bucket do ambiente.

## Cliente TypeScript: hey-api ou AshTypescript

O front usa hoje o hey-api sobre o `openapi.json` do AshJsonApi ([04](04-front-sveltekit.md)).
O `ash_typescript` gera funções RPC tipadas, tipos e schemas Zod direto das actions, com
instalador para Svelte, mas a documentação descreve uso em SPA (cliente no browser), e o Hidra
exige BFF ([ADR 0004](../decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md)). Na fase
5, testar se ele funciona em `load` e form actions do servidor (`customFetch`, hooks de
requisição); só então decidir, por ADR.

Testado em 2026-12-01 ([ADR 0024](../decisions/0024-cliente-typescript-ash-typescript-por-evidencia.md),
aceita): funciona no servidor e por Channel, com token e permissões; o Hidra precisa ignorar o
tenant enviado pelo cliente e instalar as rotas no pipeline da API.
