# 06 — Uso por IA

Decidido por [ADR 0005](../decisions/0005-ia-como-usuario-principal.md). O Hidra tem dois
usuários: o desenvolvedor e o agente de IA que escreve a maior parte do código. Esta seção
reúne o que o framework faz para o agente acertar de primeira e, quando errar, corrigir sozinho.

## Exigências

| # | Exigência | Como o Hidra atende |
|---|---|---|
| 1 | **O agente descobre as regras sem procurar** | O pacote traz `usage-rules.md` e sub-regras em `usage-rules/` (formato da biblioteca `usage_rules`). `mix usage_rules.sync` copia tudo para o `AGENTS.md` e para as skills do projeto, junto com as regras do Ash e do Phoenix. |
| 2 | **Um jeito só de fazer cada coisa** | Para cada tarefa recorrente existe um gerador ([tabela abaixo](#tarefa--comando), contrato em [09](09-geradores.md)). O agente roda o comando em vez de escrever código repetitivo. |
| 3 | **Nada interativo** | Todo comando aceita flags com valor padrão, roda sem TTY e nunca abre prompt. `--yes` aplica; `--dry-run` mostra o diff do Igniter sem gravar. |
| 4 | **Rodar de novo é seguro** | Geradores idempotentes: a segunda execução não muda nada. O agente pode repetir um passo sem medo de duplicar código. |
| 5 | **Saída legível por máquina** | `mix hidra.check --format json` devolve as etapas e uma lista de achados com `rule`, `severity`, `file`, `line`, `message`, `why`, `fix`, `doc` e, opcional, `detail`. O código de saída é `0` sem achados e `1` com achados. |
| 6 | **O erro ensina a corrigir** | Toda regra traz "Como corrigir" com o código certo ([formato](05-lint-e-check.md#formato-da-mensagem)). |
| 7 | **A documentação funciona offline** | `mix hidra.explain <regra>` imprime o texto completo da regra, com exemplos do caso errado e do certo. A mensagem de erro aponta para esse comando, não para uma URL. |
| 8 | **Retorno rápido** | `mix hidra.check --changed` verifica só os arquivos alterados desde a branch base. As etapas rodam da mais barata para a mais cara. |
| 9 | **O estado do projeto é consultável** | `mix hidra.info --format json` é o `Ash.Info.Manifest` do projeto (o mesmo do `mix ash.manifest.dump`) com `custom.hidra` em cada action: permissão, se é pública, realm, tenancy. O agente consulta isso antes de ler arquivos. Implementado em 2026-11-27 (`Hidra.Manifest`, `mix hidra.info`). O `--format json` devolve um resumo compacto (realms, catálogo, `unused_permissions` e, por resource, campos, relacionamentos e actions com permissão), cerca de 45 vezes menor que o manifest completo, e aceita `--resource Nome`; o manifest completo fica em `--full`, para geradores. Rotas JSON:API e tenancy entram com as fases 4 e 2b. |
| 10 | **Sem saída de emergência** | Desativar regra exige ADR ([ADR 0002](../decisions/0002-documentacao-no-codigo-e-regras-no-lugar-de-comentarios.md)). O agente não tem como "calar" o lint para terminar a tarefa. |
| 11 | **Arquivos previsíveis** | Um módulo por arquivo, caminho derivado do nome, sempre o mesmo lugar para changes, validations e checks. O agente acha o código sem precisar buscar. |
| 12 | **O teste já existe** | `hidra.gen.resource` e `hidra.gen.admin` geram o teste de acesso junto. O agente parte de um teste que falha em vez de inventar um. |

## Tarefa → comando

Esta tabela vai, igual, para o `usage-rules.md`, porque é a primeira coisa que o agente precisa saber.

| Tarefa | Comando |
|---|---|
| Ver os geradores disponíveis | `mix hidra.gen --list --format json` |
| Aplicar vários geradores de uma vez | `mix hidra.plan apply plano.json --dry-run`, depois `--yes` ([09](09-geradores.md#plano)) |
| Instalar o Hidra e os módulos num projeto | `mix hidra.install --with accounts,rbac --yes` (`--realms`, `--auth`) |
| Criar um domain | `mix hidra.gen.domain Access --yes` |
| Criar um resource | `mix hidra.gen.resource Accounts.Invitation --attrs email:string --label convites --yes` (com tenant: `--tenant` ou `--global "ADR-..."`) |
| Criar uma action | `mix hidra.gen.action Accounts.User deactivate --type update --yes` |
| Criar as telas de admin de um resource | `mix hidra.gen.admin Accounts.User --nav Usuários --yes` |
| Criar as páginas do front de um resource (fase 5) | `mix hidra.gen.page Accounts.User --yes` |
| Criar uma permissão | `mix hidra.gen.permission users_invite "Convidar usuários" --yes` |
| Ver o que existe | `mix hidra.info --format json` |
| Verificar | `mix hidra.check --format json` (`--changed` durante a tarefa) |
| Entender um erro | `mix hidra.explain ash/no-ash-in-web` |
| Atualizar o contrato da API | `mix hidra.openapi` e, no front, `bun run api:gen` |
| Atualizar o framework | `mix hidra.upgrade --yes` |

## Ciclo esperado do agente

```
1. lê AGENTS.md (gerado pelo usage_rules, com o bloco do Hidra)
2. mix hidra.info --format json            → entende o projeto (resumo compacto)
3. mix hidra.gen --list --format json       → escolhe os geradores
4. mix hidra.plan apply --dry-run e --yes    → cria a estrutura (ou mix hidra.gen.* um a um)
5. edita só a lógica de negócio que a saída JSON listou
6. mix hidra.check --changed --format json → achados com "fix"
7. corrige e volta ao passo 6 até sair 0
8. mix hidra.check                         → verificação completa antes de entregar
```

## Formato JSON do `hidra.check`

```json
{
  "status": "failed",
  "steps": [
    {"name": "format", "status": "passed", "detail": null},
    {"name": "compile", "status": "passed", "detail": null},
    {"name": "credo", "status": "failed", "detail": null},
    {"name": "codegen", "status": "not_run", "detail": "etapa anterior falhou"}
  ],
  "findings": [
    {
      "rule": "ash/no-ash-in-web",
      "severity": "error",
      "file": "lib/meu_app_web/live/admin/access_live.ex",
      "line": 753,
      "message": "LiveViews não chamam Ash direto.",
      "why": "Policies, tenant e actor ficam no domain; chamada direta pula a code interface.",
      "fix": "Defina `define :list_roles, action: :list_for_management` em MeuApp.Accounts e chame `Accounts.list_roles(actor: actor)`.",
      "doc": "mix hidra.explain ash/no-ash-in-web"
    }
  ]
}
```

`steps` mostra o que rodou: `passed`, `failed`, `skipped` (com o motivo em `detail`) ou
`not_run` (uma etapa anterior falhou). Um achado sem arquivo e linha reconhecíveis traz a saída
bruta da ferramenta na chave opcional `detail`. Implementado em `Hidra.Check` e `Hidra.Finding`.

As mesmas chaves valem para os achados do front (ESLint com o formatter do `@hidra/eslint-plugin`),
para o agente tratar back e front do mesmo jeito.

## MCP (opcional)

Os mesmos comandos podem ser expostos como ferramentas MCP (`hidra_check`, `hidra_explain`,
`hidra_info`, `hidra_gen_resource`) para agentes que preferem chamar ferramentas a rodar
comandos. Não é requisito da v1: a CLI com JSON já atende qualquer agente que roda shell.
Avaliar junto com o MCP de desenvolvimento do `ash_ai` ou o Tidewave antes de criar um próprio.

## Como medir

O framework tem um conjunto de tarefas de avaliação, rodadas por um agente num projeto gerado:

- criar um resource com duas permissões e uma rota de índice;
- adicionar uma action e expô-la no front com `can()`;
- corrigir um projeto com três violações plantadas.

Métricas:

- quantas tarefas terminam com `hidra.check` passando;
- quantas iterações do ciclo cada uma levou;
- se o agente desativou ou contornou alguma regra (deve ser zero);
- tokens gastos por tarefa, com e sem os geradores ([09](09-geradores.md#como-medir)).

Rodar a cada release, para saber se uma mudança no framework ajudou ou atrapalhou o agente.

## Perguntas antes de gerar

Implementado na etapa 8 da modularização
([ADR 0021](../decisions/0021-hidra-modular-nucleo-de-lint-e-modulos-opcionais.md)). Um pedido
genérico não vira código direto: a IA pergunta ao usuário as escolhas que mudam a montagem e
monta o comando ou o plano com as respostas. Quem pergunta é a IA, na conversa; os comandos
continuam sem prompt.

| Momento | Comando | De onde vêm as perguntas |
|---|---|---|
| Antes de criar o projeto | `mix hidra.new --questions` | `HidraNew.Questions` (login, perfis de acesso, contas do produto, senha ou Google, admin, API, tenant, unidades, auditoria) |
| Antes de criar uma parte de negócio | `mix hidra.gen --questions --format json` | `Hidra.Module.questions/0` de cada módulo ligado: `api` (`--api`), `audit` (passo `audit`), `rbac` (`--label`), `admin` (passo `admin --nav`), `tenant` (`--tenant`/`--global`, `--unit`) |

Cada pergunta traz o texto, o porquê, `when` (só vale com certa resposta de outra) e as respostas
com o efeito exato: módulo do `--with`, opção do gerador, passo do plano ou comando a rodar
depois. Os testes de cada pacote conferem que todo efeito existe nos geradores
(`Hidra.Questions.problems/1`) e que as respostas viram passos que o `hidra.plan` aceita; no
archive, que viram opções válidas do `hidra.new`. O `AGENTS.md` gerado e as regras de uso mandam
perguntar antes de gerar.

