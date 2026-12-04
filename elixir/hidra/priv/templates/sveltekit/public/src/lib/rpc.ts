import { apiUrl } from '#lib/config.js';
import { getToken } from '#lib/auth/token.js';

/**
 * Opções para as funções do ash_typescript (`#lib/ash/ash_rpc.js`): o token do cliente como
 * Bearer e a URL do backend. O tenant nunca vai do cliente: o backend o tira da conta.
 *
 *     const posts = await listPosts({ fields: ['title'], ...(await rpc()) });
 */
export async function rpc() {
	const token = await getToken();
	const headers: Record<string, string> = token ? { authorization: `Bearer ${token}` } : {};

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
