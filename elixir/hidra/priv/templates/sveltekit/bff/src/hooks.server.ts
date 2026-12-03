import type { Handle } from '@sveltejs/kit/hooks';
import { tokenCookie } from '#lib/server/config.js';
import { fetchSession } from '#lib/server/auth.js';

/** A cada requisição: lê o token do cookie e relê a sessão no backend (revogação vale no próximo clique). */
export const handle: Handle = async ({ event, resolve }) => {
	const token = event.cookies.get(tokenCookie) ?? null;
	const session = token ? await fetchSession(token) : null;

	if (token && !session) event.cookies.delete(tokenCookie, { path: '/' });

	event.locals.token = session ? token : null;
	event.locals.session = session;

	return resolve(event);
};
