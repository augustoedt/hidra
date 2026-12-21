# Changelog

Mudanças por versão do Hidra. Todos os pacotes (`hidra`, `hidra_accounts`, `hidra_rbac`,
`hidra_admin`, `hidra_tenant`, `hidra_new`) saem juntos, com a mesma versão, numa tag
`vX.Y.Z` deste repositório. Para fixar a versão num projeto, use `tag:` nas dependências:

```elixir
{:hidra_accounts, github: "augustoedt/hidra", sparse: "elixir/hidra_accounts", tag: "v0.1.1", override: true}
```

O gerador não sobrescreve arquivos que já existem no projeto (`UserSocket`, `RpcChannel`,
`SessionController`...): quando uma correção muda código gerado, a seção "Projetos já gerados"
da versão diz o que trocar à mão.

## v0.1.1 — 2026-12-21

### Segurança

- **Socket autenticado só na conexão.** O `UserSocket` gerado (módulo `typescript` com o
  `accounts`) validava o token só no `connect`, e o `RpcChannel` executava com o ator guardado na
  conexão: depois de logout, token vencido, conta suspensa ou papel trocado, um socket já aberto
  continuava agindo com o ator antigo. Agora a sessão é conferida no `join` e em cada comando
  (`Hidra.Account.SocketSession.revalidate/1`), e o canal fecha com `session_expired` quando ela
  não vale mais. Quando não dá para conferir (banco fora), o comando é recusado com
  `session_unavailable` e o canal fica aberto: o cliente não perde a sessão por falha de
  infraestrutura.
- **Logout fecha o socket na hora.** O `id/1` do socket passa a ser a sessão
  (`"socket_session:<jti>"`), e o `DELETE /api/session` derruba os sockets abertos com o token.
  Só derruba a sessão de um token com assinatura válida: um token forjado com o `jti` de outra
  pessoa não fecha o socket dela.
- **Logout de conta com tenant não revogava o token** (falha anterior a esta versão). O
  `Hidra.Access.Plug` põe o tenant da conta no `conn`, e o helper de revogação do AshAuthentication
  verificava o token (global, ADR 0022) com esse tenant, recusava e não revogava: o logout
  respondia 204 e o token seguia válido. Agora a revogação usa `tenant: nil`.
- **O socket não guarda o token.** Fica só a identificação da sessão (`jti`, `sub`, vencimento).
- **Front `public` volta ao login quando a sessão cai.** O `src/lib/socket.ts` gerado apaga o token
  e vai ao login com a resposta `session_expired` de um canal, e, quando o socket fecha (logout em
  outra aba, revogação), pergunta à API (`GET /api/session`): só o 401 encerra; API fora mantém o
  token. Só a sessão da conexão atual é encerrada: resposta atrasada de uma conexão antiga, ou de um
  token que outra aba já trocou, não apaga o token novo.
- **`GET /api/session` responde 503, não 401, quando não dá para conferir a sessão** (banco fora,
  ao ler o token, a conta ou o papel). O acesso continua negado; a diferença é que o cliente não
  apaga uma credencial que pode valer. Antes, essa falha virava 401.

### Adicionado

- `Hidra.Account.SocketSession` (`hidra_accounts`): `connect/4`, `revalidate/1`, `id/1`,
  `topic/1`, `sign_out/2` e `disconnect/2`.
- `Hidra.Account.Credential` (`hidra_accounts`): confere token e conta separando "não vale" de "não
  deu para conferir"; `bearer_unavailable?/2` é o que o `GET /api/session` usa para responder 503,
  com qualquer pipeline (`load_from_bearer` do AshAuthentication.Phoenix ou
  `Hidra.Account.Plug.Bearer`).
- `Hidra.Access.Session.load_active/1` (`hidra_rbac`): `{:ok, conta}`, `{:error, :refused}` ou
  `{:error, :unavailable}`; o `Hidra.Access.Plug` também marca `hidra_session_unavailable`.
  `active_user/1` continua igual.
- Regra do lint `accounts/channel-revalidates` (com o `accounts`): todo `handle_in/3` de Channel
  confere a sessão com `SocketSession.revalidate/1`. É heurística: confere que a chamada existe,
  não a ordem nem o uso do retorno.
- Regras de uso: a seção "Phoenix Channels" ganha a sessão (connect, `id/1`, `revalidate` no
  `handle_in` e no `handle_info` de push; o que fazer quando a sessão cai é decisão do produto).
- Testes gerados: `user_socket_test` (logout com o canal aberto, token vencido, conta suspensa,
  papel trocado, novo `join` recusado, socket sem o token) e `session_test` (logout fecha o
  socket; token forjado não).

### Projetos já gerados

Atualize as dependências do Hidra para `tag: "v0.1.1"` (todas juntas) e troque o código gerado
abaixo. Rode `mix test` e `mix hidra.check` depois: a regra `accounts/channel-revalidates` passa a
acusar `handle_in` de Channels próprios que não revalidam.

`lib/meu_app_web/user_socket.ex` (com o rbac; sem ele, só `SocketSession.connect(socket, :meu_app, token)`):

```elixir
alias Hidra.Access.{Session, Tenant}
alias Hidra.Account.SocketSession

@impl true
def connect(%{"token" => token}, socket, _connect_info) do
  SocketSession.connect(socket, :meu_app, token,
    load: &Session.load_active/1,
    tenant: &Tenant.of/1
  )
end

def connect(_params, _socket, _connect_info), do: :error

@impl true
def id(socket), do: SocketSession.id(socket)
```

`lib/meu_app_web/rpc_channel.ex`:

```elixir
alias Hidra.Account.SocketSession

@impl true
def join("rpc:" <> _topic, _payload, socket) do
  case SocketSession.revalidate(socket) do
    {:ok, socket} -> {:ok, socket}
    {:error, reason} -> {:error, %{reason: Atom.to_string(reason)}}
  end
end

@impl true
def handle_in(event, params, socket) when event in ["run", "validate"] do
  case SocketSession.revalidate(socket) do
    {:ok, socket} ->
      {:reply, {:ok, rpc(event, params, socket)}, socket}

    {:error, :session_unavailable} ->
      {:reply, {:error, %{reason: "session_unavailable"}}, socket}

    {:error, :session_expired} ->
      {:stop, {:shutdown, :session_expired}, {:error, %{reason: "session_expired"}}, socket}
  end
end

defp rpc("run", params, socket), do: Hidra.Rpc.run(:meu_app, socket, params)
defp rpc("validate", params, socket), do: Hidra.Rpc.validate(:meu_app, socket, params)
```

`SessionController`, no `show/2` (503 quando não dá para conferir a sessão) e no `delete/2` (vale
também para projeto com tenant sem socket, pela correção do logout):

```elixir
alias Hidra.Account.{Credential, Session, SocketSession}

def show(conn, _params) do
  case conn.assigns[:current_user] do
    %{} = user ->
      json(conn, Session.payload(user))

    nil ->
      if unavailable?(conn),
        do: conn |> put_status(503) |> json(%{error: "não foi possível conferir a sessão"}),
        else: conn |> put_status(401) |> json(%{error: "sem sessão"})
  end
end

defp unavailable?(conn) do
  conn.assigns[:hidra_session_unavailable] == true or
    Credential.bearer_unavailable?(conn, :meu_app)
end

def delete(conn, _params) do
  conn
  |> SocketSession.sign_out(:meu_app)
  |> send_resp(204, "")
end
```

No front `public` com o módulo `typescript`, copie `src/lib/socket.ts` e `src/lib/socket.test.ts`
do template da v0.1.1, no repositório do Hidra:
[`elixir/hidra/priv/templates/sveltekit/public-typescript/src/lib/`](https://github.com/augustoedt/hidra/tree/v0.1.1/elixir/hidra/priv/templates/sveltekit/public-typescript/src/lib).

Os testes novos de socket e de sessão saem ao apagar `test/meu_app_web/user_socket_test.exs` e
`test/meu_app_web/session_test.exs` e rodar de novo `mix hidra.typescript.install --yes` e
`mix hidra.accounts.install --api --yes` (o gerador só cria o que falta). Antes, guarde as mudanças
próprias desses dois arquivos para reaplicar, e repita as opções da instalação original
(`--realms`, `--auth`, `--rbac`): sem `--realms`, o instalador usa os realms padrão.

## v0.1.0 — 2026-12-16

Primeira versão marcada. Núcleo de lint e `hidra.check`, módulos `accounts`, `rbac`, `admin`,
`api`, `audit`, `tenant`, `typescript`, `ratelimit` e `storage`, front SvelteKit (`bff` e
`public`; tailwind, daisyUI e shadcn), `hidra.new` com layouts `monorepo` e `single`, e a skill
`hidra`.

Inclui, entre as últimas mudanças antes da tag:

- regras `ash/no-system-actor-in-web` (a web não usa o ator de sistema) e
  `ash/actor-from-session` (o `actor:` vem da sessão, nunca de params, payload ou mapa escrito na
  hora), e a seção "Phoenix Channels" nas regras de uso;
- ordem das policies do bloco `permissions` (rbac): as geradas entram depois do último `bypass`
  escrito no resource; com o AshAuthentication 4.15.3, o segundo login com Google era recusado.
