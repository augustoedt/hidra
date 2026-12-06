# Contrato dos comandos

Para quem orquestra (um agente que só consulta esta skill e monta o próprio plano). Garantias
de todos os comandos do Hidra:

- **Sem prompt.** Rodam sem terminal interativo; o que seria pergunta vira flag com padrão.
- **JSON na última linha** (`--format json` onde houver; o `hidra.new` sempre). As linhas antes
  são log de compilação: leia só a última.
- **Código de saída:** `0` sem achados ou com sucesso; `1` com achados ou falha.
- **Erro com a correção:** todo achado traz a regra, o motivo e como corrigir.
- **Idempotentes:** gerador e instalador não sobrescrevem o que existe; rodar de novo é seguro.

Comandos de `mix hidra.*` dentro do projeto rodam onde está o `mix.exs`: `api/` no layout
`monorepo`, a raiz no `single`.

## Antes do projeto

| Comando | Saída (última linha) |
|---|---|
| `bash <skill>/scripts/preflight.sh [--install] [--front]` | `{"ok","missing":[str],"installed":[str],"db_port","api_port","web_port","notes":[str]}`; sai 1 com `missing` |
| `mix hidra.new --questions` | `{"questions":[{"id","text","why","when","answers":[{"value","label","effect":{"with":[..],...}}]}]}` |
| `mix hidra.new <nome> [flags]` | sucesso: `{"ok":true,"path","app","modules","layout","steps":[str],"next":[str],"front":{"mode","run","e2e"}\|null,"dev_account":str\|null}`; falha (sai 1): `{"ok":false,"step":str,"output":str}` |

Flags do `hidra.new`: [novo-projeto.md](novo-projeto.md). `when` de uma pergunta é a condição
(outra resposta) para ela valer; `effect` diz o que a resposta põe nas flags.

## Dentro do projeto

| Comando | Para quê | Saída |
|---|---|---|
| `mix hidra.gen --questions --format json` | perguntas antes de gerar uma parte nova | `{"questions":[{"id","module","type","text","when","answers":[...]}]}` |
| `mix hidra.gen --list --format json` | geradores dos módulos ligados | `{"generators":[{"name","task","description","args","flags","requires","generates"}]}` |
| `mix hidra.gen.<nome> ... --yes` | gerar (resource, action, integration, attachment, permission, admin, web) | diff aplicado; avisos do Igniter |
| `mix hidra.plan validate plano.json` | conferir vários passos | `{"ok":true,"steps":N}` ou sai 1 com `{"ok":false,"problems":[...]}` |
| `mix hidra.plan apply plano.json --yes` | aplicar o plano, `ash.codegen` e `hidra.check` | `{"ok":true,...}` com os arquivos e o que falta escrever |
| `mix hidra.check --format json [--changed] [--only a,b]` | verificar | `{"status":"passed"\|"failed","steps":[{"name","status","detail"}],"findings":[finding]}` |
| `mix hidra.explain <regra> --format json` | texto completo de uma regra | `{"id","module","message","why","fix","origin","bad","good",...}` |
| `mix hidra.explain --list` | regras dos módulos ligados | lista |
| `mix hidra.info --format json [--resource Nome]` | o que existe: resources, actions e a permissão de cada uma | JSON do manifest |
| `mix hidra.typescript.output [pasta ou .ts]` | mostrar ou trocar o destino do cliente TypeScript | `{"ok":true,"output_file","changed"}` |

`finding`: `{"rule","severity","file","line","message","why","fix","doc","detail"?}`.

Formato do plano:

```json
{"steps": [
  {"gen": "resource", "args": ["Blog.Post"], "opts": {"attrs": "title:string:required", "api": true}},
  {"gen": "action", "args": ["Blog.Post", "publish"], "opts": {"type": "update", "permission": "posts_manage"}}
]}
```

## Ciclo de uma tarefa

1. `mix hidra.info --format json` para saber o que existe.
2. Pedido genérico: `mix hidra.gen --questions --format json` e perguntas ao usuário.
3. `mix hidra.gen --list --format json`, um plano e `mix hidra.plan apply plano.json --yes`.
4. Escrever só o corpo que o gerador deixou para o projeto (o `run` de uma action, uma regra).
5. `mix hidra.check --format json`: com achado, `mix hidra.explain <regra>`, corrigir, repetir.
