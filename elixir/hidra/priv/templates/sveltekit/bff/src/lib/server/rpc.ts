import { apiUrl } from './config.js';

/**
 * Opções para as funções do ash_typescript (`$lib/server/ash`): o token desta requisição e a URL
 * do backend. Montadas por requisição, nunca num cliente global (um cliente global usaria o
 * token de outra pessoa).
 *
 *     const posts = await listPosts({ fields: ['title'], ...rpc(locals) });
 */
export function rpc(locals: App.Locals) {
	const headers: Record<string, string> = locals.token
		? { authorization: `Bearer ${locals.token}` }
		: {};

	return {
		headers,
		customFetch: (input: RequestInfo | URL, init?: RequestInit) =>
			fetch(`${apiUrl}${path(input)}`, init)
	};
}

/** O caminho que a função gerada pediu (`/rpc/run`), em qualquer das formas do `fetch`. */
function path(input: RequestInfo | URL): string {
	if (typeof input === 'string') return input;
	if (input instanceof URL) return `${input.pathname}${input.search}`;
	return new URL(input.url).pathname;
}
