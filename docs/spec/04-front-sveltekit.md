# 04 — Front SvelteKit

Decidido por [ADR 0004](../decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md).

## Base

`mix hidra.gen.web` (rodado em `api/`) cria o `web/` ao lado do `api/`
([ADR 0025](../decisions/0025-modos-de-front-e-base-visual.md), modo `bff`, base `tailwind`):

1. `sv create` na versão fixada no gerador (`sv@1.7.1`): TypeScript, Tailwind com typography e
   forms, Prettier, ESLint e `adapter-bun`, instalando com o Bun;
2. os templates do Hidra por cima (`priv/templates/sveltekit/`: `shared/`, o modo e a base
   visual). O que já existe não é sobrescrito; só o `app.d.ts` e a página de boas-vindas do
   `sv create`, enquanto intocados, são trocados;
3. com o módulo `typescript`: `zod`, `phoenix` e `@types/phoenix` em versões fixas, e a saída do
   `ash_typescript` apontada para `web/src/lib/server/ash/` (fora do Prettier e do ESLint).

Sem pacotes npm próprios por ora ([plano](../plans/front.md)). Tradução, `shadcn`/`daisyui`, o
modo `public` e o admin em Svelte vêm nas próximas partes.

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

## TypeScript

- `sv create --types ts` com `strict`; todo arquivo em `src/` é `.ts` ou `.svelte` com
  `<script lang="ts">`;
- imports internos pelo `#lib/...` do `package.json` (o padrão do SvelteKit da versão fixada);
- `bun run check` (`svelte-check`) e `bun run lint` (Prettier e ESLint com tipos) fazem parte do
  `hidra.check` (etapa `web`, regra `check/web`), sem erros nem avisos.

## Fluxo de uma requisição

1. `hooks.server.ts` lê o cookie `hidra_token` (httpOnly, só o servidor vê o token).
2. Chama `GET /api/session` e guarda o token e a sessão em `locals`: conta, realm, papel,
   `permissions` efetivas, tenant e unidade. O front nunca envia o tenant: o backend o tira do
   ator. A sessão é relida a cada requisição, então uma permissão ou um token revogado vale no
   próximo clique (o cookie inválido é apagado).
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

