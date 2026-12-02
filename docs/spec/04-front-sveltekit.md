# 04 — Front SvelteKit

Decidido por [ADR 0004](../decisions/0004-front-fala-com-o-backend-so-pelo-servidor.md).

## Base

SvelteKit em TypeScript estrito ([abaixo](#typescript)), Tailwind com typography e forms, shadcn-svelte, Paraglide (pt-br, en),
ESLint, Prettier, Vitest, Playwright, `svelte-adapter-bun`, gerenciador de pacotes bun. A
`sv create` roda com a versão fixada no framework, e o template do Hidra é aplicado por cima pelos
add-ons do `@hidra/sv` ([09](09-geradores.md#add-ons-do-sv)). A troca do hey-api pelo
`ash_typescript` foi testado e é a escolha do [ADR 0024](../decisions/0024-cliente-typescript-ash-typescript-por-evidencia.md) ([10](10-modulos.md#cliente-typescript-hey-api-ou-ashtypescript)).

## Estrutura gerada

```
web/                                 dentro do monorepo, ao lado de api/
├── hidra.config.ts                 openapi: '../api/priv/openapi.json'; URL do backend por ambiente
├── openapi-ts.config.ts            hey-api com os plugins de SDK, tipos e zod
├── src/hooks.server.ts             sessão + cliente da API por requisição
├── src/lib/server/api/             SDK gerado (não editar; regenerado por `bun run api:gen`)
├── src/lib/server/session.ts       leitura do cookie e GET /api/session
├── src/lib/auth/can.ts             can(session, permission)
├── src/lib/primitives/             único lugar onde $effect é permitido
├── src/routes/(auth)/login/        página e form action de login
├── src/routes/(app)/+layout.server.ts   guarda: sem sessão → /login
├── src/routes/(app)/+layout.svelte      shell da área segura (sidebar, usuário, sair)
└── src/routes/(app)/admin/         só com --admin api (template de 08-admin.md)
```

## TypeScript

O front é TypeScript, não JavaScript:

- `sv create` roda com `--types ts`; `tsconfig.json` com `strict: true`, `noUncheckedIndexedAccess`
  e `noImplicitOverride`;
- todo arquivo em `src/` é `.ts` ou `.svelte` com `<script lang="ts">`;
- configuração em `.ts` onde a ferramenta aceita (`vite.config.ts`, `eslint.config.ts`,
  `hidra.config.ts`, `openapi-ts.config.ts`, `playwright.config.ts`). A exceção é o
  `svelte.config.js`, enquanto o SvelteKit da versão fixada não ler `.ts`; ela fica listada no
  `@hidra/eslint-plugin` e em mais nenhum lugar;
- `bun run check` (`svelte-check`) faz parte do `hidra.check`, sem erros nem avisos;
- os pacotes `@hidra/sveltekit` e `@hidra/eslint-plugin` são escritos em TypeScript e publicam os tipos.

## Fluxo de uma requisição

1. `hooks.server.ts` lê o cookie de sessão (httpOnly, só o servidor vê o token).
2. Cria um cliente hey-api **para esta requisição** com `baseUrl` e o bearer token, e guarda em `locals.api`.
3. Chama `GET /api/session` e guarda o resultado em `locals.session`: usuário, realm, `permissions`,
   módulos e, com tenancy ligada, o tenant ativo. O front nunca envia o tenant: o backend o tira do ator. A sessão é relida a cada requisição, então uma permissão revogada vale no próximo clique.
4. `+layout.server.ts` do grupo `(app)` redireciona para `/login` se não houver sessão.
5. `+page.server.ts` chama `locals.api` e devolve só o que a página precisa.

O cliente por requisição não é detalhe: um cliente global com o token configurado faria uma
requisição usar o token de outro usuário.

## Validação

O plugin `zod` do hey-api gera os schemas, e o cliente valida as respostas com eles. Resposta
fora do contrato falha no servidor do front com um erro claro, em vez de chegar à tela como `undefined`.

## Padrões de página

```ts
// src/routes/(app)/users/+page.server.ts
export const load = async ({ locals }) => {
  const { data } = await locals.api.listUsers({ query: { page: { limit: 20 } } });
  return { users: data };
};
```

```svelte
<!-- src/routes/(app)/users/+page.svelte -->
<script lang="ts">
  import { can } from '$lib/auth/can';
  let { data } = $props();
</script>

{#if can(data.session, 'users_manage')}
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

