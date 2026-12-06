import type { Handle } from '@sveltejs/kit/hooks';
import { tokenCookie } from '#lib/server/config.js';
import { fetchSession } from '#lib/server/auth.js';

/**
 * A cada requisição: lê o token do cookie e relê a sessão no backend (revogação vale no próximo
 * clique). Só o 401 apaga o cookie; com a API fora do ar, a área segura mostra a página de erro e
 * a sessão continua quando a API voltar.
 */
export const handle: Handle = async ({ event, resolve }) => {
	const token = event.cookies.get(tokenCookie) ?? null;
	const result = token ? await fetchSession(token) : null;

	if (result?.kind === 'invalid') event.cookies.delete(tokenCookie, { path: '/' });

	event.locals.token = result?.kind === 'invalid' ? null : token;
	event.locals.session = result?.kind === 'ok' ? result.session : null;
	event.locals.unavailable = result?.kind === 'unavailable';

	return resolve(event);
};
