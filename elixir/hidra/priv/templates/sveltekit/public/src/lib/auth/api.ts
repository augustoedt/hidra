import type { Session } from '#lib/session.js';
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

/** A sessão da conta do token, ou `null` quando o token não vale mais (vencido, revogado). */
export async function fetchSession(token: string): Promise<Session | null> {
	const response = await fetch(`${apiUrl}/api/session`, {
		headers: { authorization: `Bearer ${token}` }
	});

	return response.ok ? ((await response.json()) as Session) : null;
}

/** Logout: revoga o token no backend (`DELETE /api/session`). */
export async function signOut(token: string): Promise<void> {
	await fetch(`${apiUrl}/api/session`, {
		method: 'DELETE',
		headers: { authorization: `Bearer ${token}` }
	});
}
