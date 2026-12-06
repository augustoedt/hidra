import type { Session, SessionResult } from '#lib/session.js';
import { apiUrl } from '#lib/config.js';

/** Login pela API do Hidra (`POST /api/auth/user/password/sign_in`): o token, ou `null`. */
export async function signIn(email: string, password: string): Promise<string | null> {
	const response = await fetch(`${apiUrl}/api/auth/user/password/sign_in`, {
		method: 'POST',
		headers: { 'content-type': 'application/json' },
		body: JSON.stringify({ user: { email, password } })
	});

	if (!response.ok) return null;
	const body = (await response.json()) as { token?: string };
	return body.token ?? null;
}

/**
 * A sessão da conta do token (`GET /api/session`). Só 401 quer dizer token inválido; rede fora
 * ou erro do servidor é `unavailable`, e quem chama não apaga a credencial por isso.
 */
export async function fetchSession(token: string): Promise<SessionResult> {
	try {
		const response = await fetch(`${apiUrl}/api/session`, {
			headers: { authorization: `Bearer ${token}` }
		});

		if (response.ok) return { kind: 'ok', session: (await response.json()) as Session };
		if (response.status === 401) return { kind: 'invalid' };
		return { kind: 'unavailable' };
	} catch {
		return { kind: 'unavailable' };
	}
}

/**
 * Logout: revoga o token no backend (`DELETE /api/session`). `true` quando a API confirmou (ou o
 * token já não valia); `false` quando não deu para confirmar, e o token pode seguir valendo.
 */
export async function signOut(token: string): Promise<boolean> {
	try {
		const response = await fetch(`${apiUrl}/api/session`, {
			method: 'DELETE',
			headers: { authorization: `Bearer ${token}` }
		});

		return response.ok || response.status === 401;
	} catch {
		return false;
	}
}
