# Regras de uso do Hidra

O Hidra verifica se o projeto Phoenix + Ash segue o padrão. As regras não são sugestões: o
`mix hidra.check` falha quando uma delas é violada, e não existe forma de calá-la sem um ADR.

## Tarefa → comando

| Tarefa | Comando |
|---|---|
| Instalar contas e RBAC | `mix hidra.install --yes` (`--realms`, `--auth password,google`) |
| Ver o que existe (resources, actions, permissão de cada uma) | `mix hidra.info --format json` (`--resource Nome` para um só) |
| Verificar durante a tarefa | `mix hidra.check --changed --format json` |
| Verificar antes de entregar | `mix hidra.check --format json` |
| Entender um achado | `mix hidra.explain <regra>` (ex.: `mix hidra.explain ash/no-ash-in-web`) |
| Listar as regras | `mix hidra.explain --list` |

Todos os comandos rodam sem prompt. Código de saída `0` significa sem achados; `1`, com achados.

## Ciclo

1. Rode `mix hidra.info --format json` (ou `--resource Nome`) para ver resources, actions e
   permissões antes de abrir arquivos.
2. Faça a mudança.
3. Rode `mix hidra.check --changed --format json`.
4. Para cada achado, aplique o `fix`. Se não entender, rode o comando em `doc`.
5. Repita até `"status": "passed"`.
6. Rode `mix hidra.check --format json` completo antes de entregar.

## Proibido

- Desativar uma regra com `# credo:disable-*` sem citar um ADR (`ADR-NNNN`) na mesma linha.
  Isso é a regra `docs/no-silent-disable`, e o `hidra.check` a verifica fora do Credo, então
  `credo:disable-for-this-file` não esconde o achado.
- Editar `.credo.exs` para remover o plugin `Hidra.Credo` ou desligar um check dele.
- Tirar `Hidra.Domain` de um domain, exportar um resource no `use Boundary` ou usar
  `primary_read_warning?: false` para calar um achado.
- Contornar um achado mudando o código só para enganar o check (por exemplo, `apply(Ash, :read!, …)`).
  Corrija a causa descrita em `why`.

## Qual ferramenta do Ash usar

Resumo da tabela "Choosing the Right Tool" do guia Multi-Step Actions do Ash
(`deps/ash/documentation/topics/advanced/multi-step-actions.md`):

| Preciso de… | Use |
|---|---|
| Alterar dados num create, update ou destroy | change (módulo, com `atomic/3` quando der) |
| Alterar a query de uma read | preparation |
| Criar ou alterar registros relacionados que vêm na entrada | `manage_relationship` |
| Efeito colateral antes ou depois da action | hook (`before_action`, `after_action`, `after_transaction`) |
| Outros resources reagirem sem a action saber deles | signals |
| Vários passos dependentes ou serviços externos com desfazer | Reactor numa generic action |
| Operação que não é create/read/update/destroy | generic action (`action :nome, :tipo`) |
| Trabalho durável (fila, agendamento) | AshOban |

Nunca uma transação montada à mão (`Ash.transaction`), nem lógica de negócio na web.

## Regras atuais

Detalhes, exemplos e o caso certo de cada regra em [usage-rules/regras.md](usage-rules/regras.md)
ou com `mix hidra.explain <regra>`.

- `ash/no-ash-in-web`: a web chama a code interface do domain, não `Ash.*`.
- `ash/no-authorize-false-in-web`: a web passa o actor; nunca `authorize?: false`.
- `docs/no-silent-disable`: regra desativada só com ADR na mesma linha.
- `api/*` (verifiers de `Hidra.Domain`, falham na compilação): rotas no domain; `index` sobre
  read paginada; `patch`/`delete` sem aggregates na resposta; resource exposto com policies; read
  primário sem preparation nem filtro; nada com nome de segredo `public? true`.
- Resource novo: `use Hidra.Resource`, nunca `use Ash.Resource` (`rbac/resource-authorized`).
- `rbac/*` (verifiers de `Hidra.Dsl.Permissions`): toda action está no bloco `permissions` com uma
  permissão do catálogo ou em `public`; policy escrita à mão nunca compara o papel do ator.
- `boundary/forbidden-reference`: a web só referencia os domains, nunca um resource ou o `Repo`.
  Formulário: `MeuApp.Accounts.form_to_<action>(...)`.
- `check/*`: achados das etapas do `hidra.check` (format, compile, credo, codegen, test), incluindo
  `check/boundary-config` quando o projeto Ash não tem o compilador `:boundary`.
