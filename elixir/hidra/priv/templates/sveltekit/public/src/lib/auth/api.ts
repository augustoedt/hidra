import type { Session, SessionResult, SignInResult } from '#lib/session.js';
import { apiUrl } from '#lib/config.js';

/**
 * Login pela API do Hidra (`POST /api/auth/user/password/sign_in`): o token, ou o motivo. 429 é o
 * limite de tentativas (módulo ratelimit); rede fora ou 5xx, a API fora do ar.
 */
export async function signIn(email: string, password: string): Promise<SignInResult> {
	try {
		const response = await fetch(`${apiUrl}/api/auth/user/password/sign_in`, {
			method: 'POST',
			headers: { 'content-type': 'application/json' },
			body: JSON.stringify({ user: { email, password } })
		});

		if (response.status === 429) return { kind: 'limited' };
		if (response.status >= 500) return { kind: 'unavailable' };
		if (!response.ok) return { kind: 'invalid' };

		const body = (await response.json()) as { token?: string };
		return body.token ? { kind: 'ok', token: body.token } : { kind: 'invalid' };
	} catch {
		return { kind: 'unavailable' };
	}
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
