import { fetchSession } from '#lib/auth/api.js';
import { clearToken, getToken } from '#lib/auth/token.js';
import type { LayoutLoad } from './$types';

// App estático (adapter-static com fallback): tudo roda no navegador.
export const ssr = false;
export const prerender = false;

/**
 * Lê a sessão do token ao abrir o app e a cada `invalidate('hidra:session')` (login, logout).
 * Token que deixou de valer (revogado, vencido) é apagado e a área segura volta ao login.
 */
export const load: LayoutLoad = async ({ depends }) => {
	depends('hidra:session');

	const token = await getToken();
	const session = token ? await fetchSession(token) : null;

	if (token && !session) await clearToken();
	return { session };
};
