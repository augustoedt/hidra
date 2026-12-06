import { fetchSession } from '#lib/auth/api.js';
import { clearToken, getToken } from '#lib/auth/token.js';
import type { LayoutLoad } from './$types';

// App estático (adapter-static com fallback): tudo roda no navegador.
export const ssr = false;
export const prerender = false;

/**
 * Lê a sessão do token ao abrir o app e a cada `invalidate('hidra:session')` (login, logout). Só
 * o 401 apaga o token; com a API fora do ar o token fica, e a área segura mostra a página de erro.
 */
export const load: LayoutLoad = async ({ depends }) => {
	depends('hidra:session');

	const token = await getToken();
	const result = token ? await fetchSession(token) : null;

	if (result?.kind === 'invalid') await clearToken();

	return {
		session: result?.kind === 'ok' ? result.session : null,
		unavailable: result?.kind === 'unavailable'
	};
};
