# 04 — Front SvelteKit

Decidido por [ADR 0004](../decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md).

## Base

`mix hidra.gen.web` (rodado em `api/`) cria o `web/` ao lado do `api/`
([ADR 0025](../decisions/0025-modos-de-front-e-base-visual.md), `--mode bff|public`, `--ui shadcn|daisyui|tailwind`;
padrão `shadcn` no `bff` e `tailwind` no `public`). O `hidra.new` o roda sozinho ([01](01-cli-e-templates.md)):

1. `sv create` na versão fixada no gerador (`sv@1.7.1`): TypeScript, Tailwind com typography e
   forms, Prettier, ESLint e o adaptador do modo (`adapter-bun` no `bff`, `adapter-static` com
   `fallback: 'index.html'` no `public`), instalando com o Bun;
2. os templates do Hidra por cima (`priv/templates/sveltekit/`: `shared/`, o modo, e a base visual
   em `ui/<base>/shared` e `ui/<base>/<modo>`). O que já existe não é sobrescrito; só a página de
   boas-vindas e, no `bff`, o `app.d.ts` do `sv create`, enquanto intocados, são trocados;
3. com o módulo `typescript`: `zod`, `phoenix` e `@types/phoenix` em versões fixas, e a saída do
   `ash_typescript` apontada para o front (fora do Prettier e do ESLint): `src/lib/server/ash/` no
   `bff`, `src/lib/ash/` no `public`.

No `bff`, o script `build` vira `bun --bun vite build` (o `adapter-bun` só faz o build rodando no
Bun). Sem pacotes npm próprios por ora ([plano](../plans/front.md)). Tradução e o admin em Svelte
vêm depois.

## Base visual (`--ui`)

Uma ou outra, todas sobre o Tailwind; a lógica das telas (login, shell, painel) é a mesma, muda a
marcação. Cada base traz o próprio `src/routes/layout.css` (o do `sv create`, intocado, é trocado).

| Base | O que entra | Onde trocar o visual |
|---|---|---|
| `tailwind` (padrão no `public`) | classes do Tailwind, `@tailwindcss/forms` | nas próprias telas |
| `daisyui` | `daisyui@5.8.1`; temas prontos desligados (`themes: false`) | `src/routes/theme.css` (cores, raios; um segundo tema com `prefersdark` dá o modo escuro) |
| `shadcn` (padrão no `bff`) | `shadcn-svelte@1.8.1` e dependências fixas; `components.json`; tema do preset padrão no `layout.css`; `alert badge button card field input label separator` pelo `shadcn-svelte add` | `shadcn-svelte init --preset <código>` ou as variáveis do `layout.css` |

No `daisyui` e no `shadcn` o `@tailwindcss/forms` sai (reestiliza os inputs deles). Os componentes
do shadcn ficam em `src/lib/components/ui/`, fora do ESLint (código de terceiro, atualizado por
`shadcn-svelte update`). O gerador não usa o `shadcn-svelte init`, que pergunta no terminal: escreve
o que ele escreveria e roda o `add --yes`, que não pergunta.

## Estrutura gerada (modo `bff`)

```
web/                                     dentro do monorepo, ao lado de api/
├── src/env.ts                           API_URL (defineEnvVars), lido em $app/env/private
├── src/app.d.ts                         App.Locals: token e session
├── src/hooks.server.ts                  cookie → GET /api/session a cada requisição
├── src/lib/session.ts                   tipo Session (o que /api/session devolve)
├── src/lib/auth/can.ts                  can(session, permission): só decide o que aparece
├── src/lib/server/auth.ts               signIn, fetchSession, signOut contra a API
├── src/lib/server/rpc.ts                rpc(locals): token e URL por requisição para o ash_typescript
├── src/lib/server/ash/                  gerado pelo `mix ash_typescript.codegen` (não editar)
├── src/routes/login/                    página e form action de login (cookie httpOnly)
├── src/routes/logout/                   form action: DELETE /api/session (revoga) e apaga o cookie
├── src/routes/(app)/+layout.server.ts   guarda: sem sessão → /login
├── src/routes/(app)/+layout.svelte      shell da área segura (conta, perfil, sair)
└── src/routes/(app)/+page.svelte        painel inicial (conta, perfil, permissões)
```

## Modo `public`

App estático (SPA, Capacitor, front em outro domínio) que fala direto com a API. Usa o
`GET /api/session` e o CORS da [03](03-api.md#sessão-e-cors); o gerador põe a origem do dev
(`http://localhost:5173`) no `cors_origins` do `config/dev.exs`, e a de produção é declarada à mão.

```
web/
├── src/env.ts                     API_URL público e estático (embutido no build)
├── src/lib/config.ts              apiUrl e socketUrl (ws:// ou wss://)
├── src/lib/auth/token.ts          get/set/clearToken, useTokenStore (troca do armazenamento), onTokenCleared
├── src/lib/auth/api.ts            signIn, fetchSession, signOut
├── src/lib/rpc.ts                 await rpc(): Bearer do cliente e URL da API para o ash_typescript
├── src/lib/socket.ts              só com typescript: connectSocket, rpcChannel, desconecta no logout
├── src/lib/ash/                   gerado pelo `mix ash_typescript.codegen` (não editar)
├── src/routes/+layout.ts          ssr = false; lê a sessão (depends 'hidra:session')
├── src/routes/(app)/+layout.ts    guarda no cliente: sem sessão → /login
└── src/routes/login/              login no cliente: guarda o token e invalida a sessão
```

- **Token:** fica no cliente, no `localStorage` por padrão. Um app Capacitor chama
  `useTokenStore({get, set, clear})` com o armazenamento seguro antes do primeiro uso; o resto
  do código não muda. O guarda no cliente só decide a navegação: quem autoriza é a API.
- **Sessão:** lida ao abrir o app e a cada `invalidate('hidra:session')` (login e logout). Token
  que deixou de valer é apagado e a área segura volta ao login.
- **Logout (os dois modos):** sai deste aparelho sempre (apaga o cookie ou o token); se a API não
  confirmou a revogação (`DELETE /api/session` sem 2xx nem 401), o login avisa que o token pode
  seguir valendo (`?saida=incompleta` no `bff`, estado da navegação no `public`).
- **Armazenamento:** o padrão guarda no `localStorage` e em memória; com o `localStorage`
  bloqueado, o login vale até recarregar a página. `onTokenChanged` avisa cada troca.
- **Socket:** `/socket` com o token atual nos `params` (relido a cada reconexão); chamadas ao
  mesmo tempo esperam a mesma conexão; trocar o token reconecta com o novo e apagar desconecta;
  `rpcChannel()` rejeita em recusa e em timeout. O phoenix.js reconecta com espera crescente.
  As funções `...Channel` do ash_typescript recebem `channel: await rpcChannel()`. Em produção,
  a origem do front também entra no `check_origin` do endpoint (o `/socket` não passa pelo CORS).
- **Build:** `API_URL=https://api.exemplo.com bun run build` gera `build/` estático com a URL
  embutida.

## TypeScript

- `sv create --types ts` com `strict`; todo arquivo em `src/` é `.ts` ou `.svelte` com
  `<script lang="ts">`;
- imports internos pelo `#lib/...` do `package.json` (o padrão do SvelteKit da versão fixada);
- `bun run check` (`svelte-check`), `bun run lint` (Prettier e ESLint com tipos) e `bun run test`
  (Vitest, projeto `server` do add-on do `sv`) fazem parte do `hidra.check` (etapa `web`, regra
  `check/web`), sem erros nem avisos. Os testes gerados cobrem a sessão (401 × 5xx × rede), o
  logout, o token (armazenamento bloqueado, troca) e o socket (conexão única, troca de token,
  timeout).
- Ponta a ponta: `e2e/session.e2e.ts` (Playwright) com o backend de pé: sem sessão vai ao login,
  senha errada mostra o erro, login abre o painel e o logout fecha a área segura. Roda com
  `E2E_EMAIL=... E2E_PASSWORD=... bun run test:e2e` (a conta de dev está no seed); `E2E_BASE_URL`
  aponta um front já rodando. Fica fora do `hidra.check`, que não sobe o backend.

## Fluxo de uma requisição

1. `hooks.server.ts` lê o cookie `hidra_token` (httpOnly, só o servidor vê o token).
2. Chama `GET /api/session` e guarda o token e a sessão em `locals`: conta, realm, papel,
   `permissions` efetivas, tenant e unidade. O front nunca envia o tenant: o backend o tira do
   ator. A sessão é relida a cada requisição, então uma permissão ou um token revogado vale no
   próximo clique. Só o 401 apaga o cookie; com a API fora do ar (rede, 5xx) o cookie fica e a
   área segura mostra a página de erro 503 (`+error.svelte`), e a sessão volta com a API.
3. `+layout.server.ts` do grupo `(app)` redireciona para `/login` se não houver sessão.
4. `+page.server.ts` chama as funções do `ash_typescript` com `...rpc(locals)` e devolve só o que a
   página precisa.

`rpc(locals)` monta as opções **por requisição**: um cliente global com o token configurado faria
uma requisição usar o token de outro usuário.

## Validação

O `ash_typescript` gera os schemas zod (`ash_zod.ts`) junto das funções; a action valida no
backend do mesmo jeito.

## Padrões de página

```ts
// src/routes/(app)/posts/+page.server.ts
import { listPosts } from '#lib/server/ash/ash_rpc.js';
import { rpc } from '#lib/server/rpc.js';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
	const result = await listPosts({ fields: ['id', 'title'], ...rpc(locals) });
	return { posts: result.success ? result.data : [] };
};
```

```svelte
<!-- src/routes/(app)/posts/+page.svelte -->
<script lang="ts">
	import { can } from '#lib/auth/can.js';
	import type { PageProps } from './$types';

	let { data }: PageProps = $props();
</script>

{#if can(data.session, 'posts_manage')}
  <!-- ações de edição -->
{/if}
```

`can()` só decide o que aparece. Quem autoriza é sempre o backend.

## Regras do front

| ID | Regra | Mecanismo |
|---|---|---|
| `front/sdk-server-only` | O SDK só é importado no servidor | Desenho: ele fica em `$lib/server/` e o SvelteKit barra o import no cliente |
| `front/no-global-api-client` | Nada cria cliente da API fora do `hooks.server.ts` | ESLint |
| `front/no-backend-fetch` | `fetch` para a URL do backend só dentro de `$lib/server/` | ESLint |
| `front/no-role-comparison` | Sem `role === …` ou `roles.includes(…)`; use `can()` | ESLint |
| `front/effect-in-primitives` | `$effect` só em `$lib/primitives/` | ESLint |
| `front/sdk-up-to-date` | O SDK foi gerado do `openapi.json` atual | Check (`bun run api:gen` + `git diff --exit-code`) |
| `front/typescript-only` | Nenhum `.js` em `src/`, todo `<script>` com `lang="ts"`, sem `any` explícito nem `@ts-ignore` | ESLint (`@typescript-eslint`) + check de arquivos |
| `front/shadcn-composition` | Regras de composição do shadcn-svelte (sem `space-y-*`, `size-*` quando largura = altura, cores semânticas) | ESLint + plugin do Tailwind |

## Variante `--admin api`

O grupo `(app)/admin` é gerado a partir do template do admin ([08](08-admin.md)): o mesmo shell
e as mesmas páginas do modo `liveview`, com shadcn-svelte. Cada página é protegida no
`+layout.server.ts` pela permissão dela (o backend também protege cada rota). A tela de papéis
consome as rotas JSON:API do `Role`, e `mix hidra.gen.admin` gera as páginas dos outros resources.

## Cliente TypeScript

Decidido por evidência no [ADR 0024](../decisions/0024-cliente-typescript-ash-typescript-por-evidencia.md):
o módulo `typescript` (`--with typescript`, ou `mix hidra.install --with typescript --yes`)
instala o `ash_typescript` do jeito do Hidra, sem o instalador dele.

- `mix hidra.gen.resource Blog.Post ... --rpc` declara no domain as funções do resource
  (`listPosts`, `getPost`, `createPost`, `updatePost`, `destroyPost`) e o teste do RPC; depois,
  `mix ash_typescript.codegen` escreve `api/priv/typescript/` (funções, tipos e Zod).
- HTTP: `POST /rpc/run` e `/rpc/validate` no pipeline `:api`, com `Authorization: Bearer <token>`
  (o do login pela API, [03](03-api.md#expor-um-resource-e-autenticar-o-cliente)). As funções
  aceitam `headers` e `customFetch`, e rodam no servidor do SvelteKit (BFF) ou num app estático.
- Channel: `new Socket("/socket", {params: {token}})` e o canal `"rpc:*"`; as funções `...Channel`
  mandam a mesma action pelo WebSocket. O socket valida o token como o HTTP (assinatura,
  propósito e revogação) e guarda a conta com o papel.
- O tenant vem só da conta: o `Hidra.Rpc` descarta o `tenant` mandado pelo cliente, e a regra
  `typescript/use-hidra-rpc` barra a chamada direta ao `AshTypescript.Rpc` na web.
- O front precisa de `zod`, `phoenix` e `@types/phoenix` (TypeScript estrito).
- Testes gerados: o do socket (token válido, inválido e revogado) e, em cada `--rpc`, o do RPC pelo
  HTTP e pelo canal. O cenário "serviço" do `hidra.new` também roda `tsc --strict` no TypeScript gerado.

