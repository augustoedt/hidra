# 09 — Geradores

Decidido por [ADR 0010](../decisions/0010-geradores-primeiro.md). Fontes: geradores do Ash e
Igniter, add-ons do `sv` ([mapa da documentação](../referencias/ash.md)).

O agente não escreve código padronizável: ele escolhe o gerador, passa os argumentos e escreve só
a lógica de negócio que sobra. Esta seção define o catálogo, o contrato de todo gerador e o plano,
que é o formato em que um modelo encomenda vários geradores de uma vez.

## Camadas

| Camada | Ferramenta | Quem escreve |
|---|---|---|
| Geradores do Ash | `ash.gen.resource`, `ash.gen.domain`, `ash.gen.enum`, `ash.gen.change`, `ash.gen.validation`, `ash.gen.preparation`, `ash.gen.custom_expression`, `ash.gen.base_resource`, `ash.extend` e os `*.install` das extensões | Ash (não reescrever) |
| Geradores do Hidra (backend) | tasks Igniter (`use Igniter.Mix.Task`) que compõem os do Ash com `Igniter.compose_task/3` e acrescentam permissões, code interface, rotas, testes | Hidra |
| Geradores do Hidra (front) | add-ons do `sv` no pacote `@hidra/sv` (`defineAddon`, transforms do `@sveltejs/sv-utils`), sobre os add-ons oficiais | Hidra |
| Componentes | CLI do shadcn-svelte, versão fixada | shadcn-svelte |
| Cliente da API | hey-api a partir do `openapi.json` ([04](04-front-sveltekit.md)); AshTypescript em avaliação | terceiros |

Igniter edita o código pela AST, e o `sv-utils` faz o mesmo em `.svelte`, `.ts` e `.json`. Por isso
o Hidra não adota geradores de texto genéricos (Plop, Hygen): eles não sabem acrescentar uma
action a um resource existente sem duplicar nem quebrar o arquivo.

## Contrato de todo gerador

1. **Sem prompt.** Todo argumento é flag com padrão; roda sem TTY.
2. **`--dry-run` e `--yes`.** `--dry-run` mostra o diff do Igniter (e o do add-on) sem gravar;
   `--yes` aplica.
3. **Idempotente.** Rodar de novo não muda nada; um arquivo já editado à mão não é sobrescrito, e
   o conflito aparece no diff.
4. **Saída JSON.** `--format json` devolve os arquivos criados e alterados, os comandos seguintes
   (por exemplo `mix ash.codegen`) e os pontos que o agente ainda precisa preencher.
5. **Gera o teste.** Teste de acesso (ator com e sem permissão) e, quando cabe, teste do front.
6. **Termina passando no `hidra.check`.** O teste do gerador confere isso.
7. **Cita a documentação.** O `@moduledoc` lista as páginas do Ash seguidas
   ([ADR 0011](../decisions/0011-documentacao-do-ash-como-fonte.md)).
8. **Template substituível.** Como no admin ([08](08-admin.md#personalizar-o-template)), o projeto
   pode copiar o template para `api/priv/hidra/templates/` com `hidra.gen.eject`.

## Estado (2026-12-06)

Implementados: `hidra.gen.domain`, `hidra.gen.resource`, `hidra.gen.action`,
`hidra.gen.integration`, `hidra.gen.web` e `hidra.gen.audit` (núcleo), `hidra.gen.permission` (rbac), `hidra.gen.admin` (admin), `hidra.gen --list` e
`hidra.plan`. Cada módulo declara os próprios geradores (`Hidra.Module.generators/0`), e o
catálogo mostra só os dos módulos ligados. O `hidra.gen.resource` muda conforme os módulos: o
rbac acrescenta `Hidra.Resource`, o bloco `permissions` e o teste por permissão (sem ele, policy
Ash comum e teste por ator); o tenant exige `--tenant [--unit]` ou `--global "ADR-..."` e gera o
teste de isolamento (`Hidra.Module.gen_context/2`). Domain novo nasce pelo `hidra.gen.domain`, e
todo domain e resource gerado sai com `@moduledoc`. Validados em projetos reais pelos testes de
integração de cada pacote e pelos cenários com Docker do `hidra.new`.
Com `--api`, o módulo api expõe o resource na JSON:API (rotas no domain, roteador e teste;
[ADR 0023](../decisions/0023-api-utilizavel-rotas-geradas-e-login-com-token.md)); com `--rpc`, o
módulo typescript declara as funções TypeScript das actions e o teste do RPC
([ADR 0024](../decisions/0024-cliente-typescript-ash-typescript-por-evidencia.md)).
Ainda não: `--format json` em cada gerador (o JSON sai do `hidra.plan`), `--web`
no `hidra.gen.resource`, `hidra.gen.change`/`validation`/`preparation` e `hidra.gen.eject`.

Com o rbac, o `hidra.gen.action` exige uma de `--permission`, `--public` ou `--own`: sem ela a action ficaria
fora do bloco `permissions` e o `rbac/every-action-covered` barraria a compilação. Os helpers de
edição (`Hidra.Gen.Igniter`) localizam o domain pelo arquivo, não pela config da VM: o
`Ash.Domain.Igniter.add_new_code_interface/5` não faz nada quando o domain não está em
`:ash_domains` carregado.

## Catálogo

| Gerador | Compõe | Gera |
|---|---|---|
| `hidra.gen.domain Access` | `ash.gen.domain`, `ash.extend` | domain com `Hidra.Domain`, `:ash_domains` e exports do Boundary |
| `hidra.gen.resource Accounts.Invitation --attrs email:ci_string:required --label convites` | `hidra.gen.domain`, `ash.gen.resource` | resource com read paginada, code interface e teste de acesso; com rbac, `Hidra.Resource` e bloco `permissions` (permissões "Ver convites"/"Gerenciar convites" e a área "Convites"; sem `--label`, o plural em inglês); com tenant, `--tenant [--unit]` ou `--global`; com `--api`, rotas JSON:API no domain e teste; previsto: com `--web`, as páginas do front |
| `hidra.gen.action Accounts.User :deactivate --type update` | edição Igniter | action, `define` no domain, permissão, rota (se exposta), teste |
| `hidra.gen.permission users_invite "Convidar usuários"` | edição Igniter | entrada no catálogo de permissões; com `--area Usuários`, o nome da área em `@areas` se ainda não houver |
| `hidra.gen.change`, `hidra.gen.validation`, `hidra.gen.preparation` | `ash.gen.change`, `ash.gen.validation`, `ash.gen.preparation` | módulo no lugar padrão, ligado na action, teste |
| `hidra.gen.admin Accounts.User` | edição Igniter ou add-on `sv` | telas do admin ([08](08-admin.md)) |
| `hidra.gen.page Accounts.User --pages index,show,form` | add-on `@hidra/sv` | páginas SvelteKit com `+page.server.ts`, form action validada pelo schema Zod gerado, `can()` nos botões |
| `hidra.gen.web --mode bff\|public --ui ...` | `sv create` e os templates do Hidra | `web/` SvelteKit ([04](04-front-sveltekit.md)); o `hidra.new` já o roda |
| `hidra.gen.integration Integracoes.Nome --actions a,b --permission p [--reactor] [--public] [--rate-limit 30/min]` | `hidra.gen.domain`, `hidra.gen.permission` | resource sem data layer com generic actions (argumento `input`, devolve o `input` até o projeto escrever o `run`), bloco `permissions` (sem rbac, policy que exige ator), Reactor com passo e `undo` por action (`--reactor`), `define` no domain e teste ([10](10-modulos.md#módulos-de-integração-formato)) |
| `hidra.gen.attachment Arquivos.Documento arquivo [--many] [--permission p]` | edição Igniter (módulo storage) | campo de arquivo (`ash_storage`), actions de anexo no bloco `permissions`, leitura pelo dono, serviço por ambiente e teste ([10](10-modulos.md#arquivos-e-s3-ash_storage)) |

O catálogo cresce por demanda: um padrão que aparece duas vezes em projetos vira gerador.

## Catálogo para o modelo

```bash
mix hidra.gen --list --format json
```

Devolve, para cada gerador: nome, descrição de uma linha, argumentos e flags com tipo e padrão,
pré-condições (por exemplo "o resource precisa existir") e o que ele gera. É o que um modelo lê
para decidir o que rodar, sem abrir código.

## Plano

Um modelo pode encomendar vários geradores num arquivo:

```json
{
  "steps": [
    {"gen": "resource", "args": ["Accounts.Invitation"], "opts": {"attrs": "email:ci_string:required", "web": true}},
    {"gen": "action", "args": ["Accounts.Invitation", "accept"], "opts": {"type": "update"}},
    {"gen": "permission", "args": ["users_invite", "Convidar usuários"]}
  ]
}
```

```bash
mix hidra.plan validate plano.json          # confere argumentos e pré-condições, sem gerar
mix hidra.plan apply plano.json --dry-run   # diff de todos os passos
mix hidra.plan apply plano.json --yes       # aplica, roda ash.codegen e hidra.check
```

`apply` para no primeiro passo que falha e diz qual foi. Como cada gerador é idempotente, o plano
corrigido pode ser aplicado de novo inteiro.

Saída: `validate` imprime `{"ok":true,"steps":N}` ou sai com 1 e
`{"ok":false,"problems":["passo 2: ..."]}`, cada problema com a correção. `apply` termina com
uma linha JSON: `files` (arquivos alterados) e `todo` (o que o agente ainda escreve, como o corpo
de uma action). `--no-check` pula o `hidra.check` final.

O plano é o ponto de corte de custo: um modelo caro escreve o plano; a execução não gasta tokens.
O que o plano não cobre (corpo de uma change, texto da interface, regra de negócio) é o que o
agente edita depois, guiado pelos pontos listados na saída JSON.

## Add-ons do `sv`

- Pacote `@hidra/sv` em `ts/sv`, em TypeScript, com `sv` como peer dependency e versão fixada.
- Escrito com `defineAddon` e `defineAddonOptions`, ordenado com `dependsOn` e `runsAfter` sobre
  os add-ons oficiais (Tailwind, ESLint, Prettier, Vitest, Playwright, Paraglide).
- Testado com `createSetupTest` do `sv/testing`.
- Chamado pelo `mix hidra.gen.*`, nunca direto pelo agente. A documentação de add-ons da
  comunidade não descreve opções em linha de comando; até isso ser confirmado na fase 5, o
  gerador Elixir grava as opções num JSON que o add-on lê.

## Como medir

As tarefas de avaliação de [06](06-uso-por-ia.md#como-medir) registram também os tokens gastos
por tarefa, com e sem os geradores. Um gerador novo só se justifica se reduz tokens ou iterações.
