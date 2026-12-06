# Front (`web/`)

SvelteKit em TypeScript, gerado pelo `mix hidra.gen.web` (o `hidra.new` já o roda). Login,
logout (revoga o token), sessão (`GET /api/session`), área segura `(app)` com shell e painel,
página de erro, cliente TypeScript por requisição e testes.

| Modo | Para quê |
|---|---|
| `bff` | o servidor do SvelteKit fala com a API; o token fica em cookie httpOnly e o navegador nunca o vê |
| `public` | app estático (outro domínio, Capacitor); o token fica no cliente e a API libera a origem no CORS |

Base visual (uma ou outra): `shadcn` (padrão no bff), `daisyui` (tema em
`src/routes/theme.css`) ou `tailwind` (padrão no public).

## Num projeto Hidra sem `web/`

De dentro de `api/` (precisa do Bun):

```bash
mix hidra.gen.web --yes                         # ../web, bff, shadcn
mix hidra.gen.web --mode public --ui daisyui --yes
mix ash_typescript.codegen                      # com o módulo typescript: o cliente vai para o web/
```

## Em repositório separado

Com o backend e o repositório do front lado a lado:

```bash
cd api && mix hidra.gen.web --path ../meu-front --mode public --yes
```

Daí em diante é um projeto SvelteKit comum (build e deploy próprios). Ele depende do backend em
dois pontos: quando o cliente TypeScript muda, `mix ash_typescript.codegen` no backend escreve
no front; e a origem de produção do front entra no `config :hidra, cors_origins: [...]` do
backend. Gerar o front sem um backend Hidra por perto não é suportado.

## Rodar e testar

```bash
cd web
cp .env.example .env                              # API_URL do backend
bun run dev
bun run check && bun run lint && bun run test     # o hidra.check do backend também roda
bunx playwright install chromium                  # uma vez
E2E_EMAIL=... E2E_PASSWORD=... bun run test:e2e  # ponta a ponta, com o backend de pé
```

A conta de dono de dev está no `api/priv/repo/seeds.exs`; não repita a senha no chat.
Produção: no bff, `bun run build` e `bun build/index.js` (com `API_URL` e `ORIGIN`); no public,
`API_URL=https://... bun run build` gera `build/` estático com a URL embutida.

## Páginas novas

Chame o cliente gerado, nunca `fetch` à mão:

```ts
// src/routes/(app)/posts/+page.server.ts (bff)
import { listPosts } from '#lib/server/ash/ash_rpc.js';
import { rpc } from '#lib/server/rpc.js';
import type { PageServerLoad } from './$types';

export const load: PageServerLoad = async ({ locals }) => {
	const result = await listPosts({ fields: ['id', 'title'], ...rpc(locals) });
	return { posts: result.success ? result.data : [] };
};
```

No public, `...(await rpc())` e, pelo socket, `channel: await rpcChannel()` (`#lib/socket.js`).
`can(session, 'permissao')` (`#lib/auth/can.js`) só decide o que aparece; quem autoriza é o
backend.
