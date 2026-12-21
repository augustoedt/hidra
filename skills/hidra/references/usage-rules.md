# Regras de uso do Hidra

O Hidra verifica se o projeto Phoenix + Ash segue o padrão. As regras não são sugestões: o
`mix hidra.check` falha quando uma delas é violada, e não existe forma de calá-la sem um ADR.

## Tarefa → comando

| Tarefa | Comando |
|---|---|
| Instalar o Hidra e módulos | `mix hidra.install --with accounts,rbac --yes` (módulos: `accounts`, `rbac`, `admin`, `api`, `audit`, `tenant`) |
| Ver o que existe (resources, actions, permissão de cada uma) | `mix hidra.info --format json` (`--resource Nome` para um só) |
| Pedido genérico de uma parte nova ("crie um blog") | `mix hidra.gen --questions --format json`: pergunte ao usuário, monte o plano com as respostas |
| Ver os geradores ligados no projeto | `mix hidra.gen --list --format json` |
| Criar código novo (domain, resource, action, permissão, tela) | o gerador do catálogo; vários de uma vez: `mix hidra.plan apply plano.json --yes` |
| Campo de arquivo num resource (foto, documento) | `mix hidra.gen.attachment Dominio.Recurso campo --yes` (módulo storage; `--many` para vários) |
| Lógica que não é registro (serviço externo, cálculo, fluxo com desfazer) | `mix hidra.gen.integration Integracoes.Nome --actions a,b --permission p --yes` (`--reactor` para passos com desfazer; `--public` sem permissão) |
| Verificar durante a tarefa | `mix hidra.check --changed --format json` |
| Verificar antes de entregar | `mix hidra.check --format json` |
| Entender um achado | `mix hidra.explain <regra>` (ex.: `mix hidra.explain struct/known-module-kind`) |
| Listar as regras dos módulos ligados | `mix hidra.explain --list` |

Todos os comandos rodam sem prompt. Código de saída `0` significa sem achados; `1`, com achados.
Os módulos do projeto estão em `config :hidra, modules`; regra e gerador de módulo desligado não
aparecem.

## Ciclo

0. Pedido genérico (uma parte nova inteira, sem os detalhes): rode
   `mix hidra.gen --questions --format json`, faça ao usuário só as perguntas que valem (respeite o
   `when`), e use o `effect` de cada resposta para montar o passo `resource` e os passos a mais do
   plano. Não presuma: uma resposta errada (dado de cliente tratado como da plataforma, recurso
   fora da API) é mais cara de desfazer do que perguntar.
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
| Vários passos dependentes ou serviços externos com desfazer | Reactor numa generic action (`mix hidra.gen.integration ... --reactor`) |
| Operação que não é create/read/update/destroy | generic action (`action :nome, :tipo`; num resource só de operações, `mix hidra.gen.integration`) |
| Trabalho durável (fila, agendamento) | AshOban |

Nunca uma transação montada à mão (`Ash.transaction`), nem lógica de negócio na web.

## Phoenix Channels

Um Channel é código da web: valem as mesmas regras de controller e LiveView.

- **Sessão** (módulo `accounts`): o socket autentica no `connect` com
  `Hidra.Account.SocketSession.connect/4`, que guarda só a identificação da sessão (nunca o token),
  e `def id(socket), do: SocketSession.id(socket)` (o logout fecha o socket na hora). Todo
  `handle_in/3` começa com `SocketSession.revalidate(socket)`: o ator guardado na conexão envelhece
  (logout, token vencido, conta suspensa, papel trocado). Com `session_expired`, encerre o canal (o
  cliente volta ao login); com `session_unavailable` (não deu para conferir, como banco fora),
  recuse o comando e mantenha o canal:

  ```elixir
  def handle_in("criar", params, socket) do
    case SocketSession.revalidate(socket) do
      {:ok, socket} ->
        {:reply, MeuApp.Pedidos.criar_pedido(params, actor: socket.assigns.ash_actor), socket}

      {:error, :session_unavailable} ->
        {:reply, {:error, %{reason: "session_unavailable"}}, socket}

      {:error, :session_expired} ->
        {:stop, {:shutdown, :session_expired}, {:error, %{reason: "session_expired"}}, socket}
    end
  end
  ```

- **Comando** (`handle_in/3`): chame a code interface do domain com o ator do socket
  (`actor: socket.assigns.ash_actor`, ou `scope:`). A regra do comando (turno, validação,
  estado) mora na action, não no `handle_in`.
- **Eventos próprios** são permitidos: o canal de RPC do `ash_typescript` não é obrigatório.
  Escolher entre ele e eventos próprios é decisão de transporte; registre num ADR do projeto.
- **Push iniciado pelo servidor** (notificação, snapshot): leia com o ator de quem vai receber, e a
  policy decide o que ele pode ver. Snapshot privado (o que só um usuário pode ver) nunca sai de
  uma leitura com o ator de sistema. No `handle_info/2` que lê com o ator do socket, revalide antes
  e, com `{:error, :session_expired}`, encerre com `{:stop, {:shutdown, :session_expired}, socket}`.
- Um id que o cliente manda é argumento da action, validado pela policy; nunca o ator.
- O que fazer quando a sessão cai (cancelar o que estava pendente, liberar um recurso) é decisão do
  produto, no
  `terminate/2` do Channel ou numa action; o Hidra só garante que a sessão caída não age mais.

## Regras atuais

Detalhes, exemplos e o caso certo de cada regra em [usage-rules/regras.md](usage-rules/regras.md)
ou com `mix hidra.explain <regra>`.

Núcleo (sempre):

- `struct/*`: dado é resource (nada de `use Ecto.Schema`); acesso a dados é action (nada de
  `Repo`, `Ecto.Query` ou SQL no negócio); regra de negócio mora num tipo do Ash (nada de
  "service" solto, salvo com ADR no `@moduledoc`); todo resource aparece num teste; todo domain
  está no `:ash_domains` e nas exports do Boundary.
- `ash/no-ash-in-web`: a web chama a code interface do domain, não `Ash.*`.
- `ash/no-authorize-false-in-web`: a web passa o actor; nunca `authorize?: false`.
- `ash/no-system-actor-in-web`: a web nunca usa o ator de sistema (vale o mesmo que
  `authorize?: false`; ele é para seed, jobs e a carga da sessão).
- `ash/actor-from-session`: o `actor:` vem da sessão (assigns ou `scope:`), nunca de params,
  payload ou de um mapa escrito na hora.
- `ash/resource-authorized`: todo resource usa `Ash.Policy.Authorizer` (com rbac, `use Hidra.Resource`).
- `docs/no-silent-disable`: regra desativada só com ADR na mesma linha.
- `api/*` (verifiers de `Hidra.Domain`, falham na compilação; módulo `api` para o contrato): rotas
  no domain; `index` sobre read paginada; `patch`/`delete` sem aggregates na resposta; resource
  exposto com policies; read primário sem preparation nem filtro; nada com nome de segredo
  `public? true`; `priv/openapi.json` atualizado.
- `boundary/forbidden-reference`: a web só referencia os domains, nunca um resource ou o `Repo`.
  Formulário: `MeuApp.Accounts.form_to_<action>(...)`.
- `check/*`: achados das etapas do `hidra.check` (format, compile, credo, codegen, test), incluindo
  `check/boundary-config` quando o projeto Ash não tem o compilador `:boundary`.

Com o módulo `accounts`:

- `accounts/active-only-subject`: o `get_by_subject` do User filtra conta ativa (token, sessão,
  LiveView e socket passam por ele).
- `accounts/channel-revalidates`: todo `handle_in/3` de um Channel da web confere a sessão com
  `SocketSession.revalidate/1` (direto ou por função do próprio módulo).

Com o módulo `rbac`:

- Resource novo: `use Hidra.Resource`, nunca `use Ash.Resource`.
- `rbac/*` (verifiers de `Hidra.Dsl.Permissions`): toda action está no bloco `permissions` com uma
  permissão do catálogo ou em `public`, `own` ou `internal`; policy escrita à mão nunca compara o
  papel do ator.

Com o módulo `tenant`:

- `tenant/*`: todo resource é de tenant (`--tenant`) ou global com ADR (`--global "ADR-..."`); o
  tenant da web vem só do `scope:`; resource de tenant tem o teste de isolamento; consulta sem
  tenant (`global? true`), identity entre tenants, action que ignora o tenant e generic action
  pedem policy ou ADR ([spec 07](https://github.com/augustoedt/hidra/blob/main/docs/spec/07-multitenancy.md)).
