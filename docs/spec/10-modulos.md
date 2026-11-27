# 10 — Módulos

Decidido por [ADR 0012](../decisions/0012-modulos-como-extensoes-ash.md). Um módulo é uma
extensão Ash ligada por flag (`--with`) ou gerador (`hidra.gen.<módulo>`). A extensão do
ecossistema vem primeiro; o Hidra escreve extensão própria só para o que falta.

Versões e maturidade abaixo foram conferidas em 2026-11-26 e mudam; a versão usada é sempre a da
matriz do pacote `hidra`.

## Catálogo

| Módulo | Extensão | Situação | O que o Hidra acrescenta |
|---|---|---|---|
| Autenticação | `ash_authentication`, `ash_authentication_phoenix` | Base, sempre instalada | Contas por realm, sessão relida por requisição ([02](02-rbac.md)) |
| Permissões | `Hidra.Dsl.Permissions` (própria) | Fase 3 | Catálogo fixo, papéis no banco ([ADR 0003](../decisions/0003-papeis-editaveis-e-catalogo-fixo.md)) |
| Histórico | `ash_paper_trail` | Base | Aba de histórico no admin |
| Arquivos e S3 | `ash_storage` (ash-project, 0.1.x) | A adotar | `--with storage`, `hidra.gen.attachment`, config do serviço por ambiente, upload no admin e no front |
| Jobs | `ash_oban` | Opcional (`--with oban`) | Regra `tenant/oban-lists-tenants` |
| Máquina de estado | `ash_state_machine` | Opcional | Gerador de transição com permissão |
| Eventos | `ash_events` | Opcional | — |
| Arquivamento | `ash_archival` | A avaliar | Destroy vira arquivamento nos resources marcados |
| Criptografia de campo | `ash_cloak` | A avaliar | — |
| Dinheiro | `ash_money`, `ash_double_entry` | A avaliar | — |
| IA | `ash_ai` | Opcional (`--with ai`) | — |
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

O gerador `hidra.gen.integration Integracoes.Nome --actions a,b` cria o resource, as generic
actions vazias, o bloco `permissions`, o `define` no domain e o teste. O projeto escreve só o
corpo de cada `run`.

## Permissões: por que uma extensão própria

| Opção | Modelo | Por que não basta sozinha |
|---|---|---|
| `ash_rbac` | Papéis declarados no código, por resource | Criar papel exige deploy; o Hidra quer papéis no banco |
| `ash_grant` (0.22, um mantenedor, descrita pelo autor como prova de conceito) | Strings de permissão `resource:instancia:acao:escopo`, escopos como `expr`, deny vence; papéis ficam a cargo de um resolver | Não gerencia papéis; é a parte que o Hidra precisa |

Decisão da fase 3: avaliar se o `Hidra.Access` usa o avaliador do `ash_grant` por baixo (o
resolver lendo os papéis do banco) ou mantém o avaliador próprio. O bloco `permissions`, os
geradores e as regras do Hidra não mudam em nenhum dos dois casos.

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
