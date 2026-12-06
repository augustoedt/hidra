/**
 * O que `GET /api/session` devolve sobre a conta logada (Hidra.Account.Session, ADR 0025).
 * Serve para decidir o que mostrar; quem autoriza é sempre o backend.
 */
export type Session = {
	user: { id: string; email: string; realm: string; status: string };
	role: { key: string; name: string | null } | null;
	permissions: string[];
	tenant: string | null;
	unit: string | null;
};

/**
 * O que a API disse sobre o token: sessão válida, token que não vale mais (401: vencido ou
 * revogado, a credencial pode ser apagada) ou API fora do ar (rede, 5xx: a credencial fica).
 */
export type SessionResult =
	| { kind: 'ok'; session: Session }
	| { kind: 'invalid' }
	| { kind: 'unavailable' };

/** O login: o token, ou por que não entrou (401, limite de tentativas, API fora do ar). */
export type SignInResult =
	| { kind: 'ok'; token: string }
	| { kind: 'invalid' }
	| { kind: 'limited' }
	| { kind: 'unavailable' };

/** A mensagem da tela de login para cada falha. */
export const signInMessages: Record<Exclude<SignInResult['kind'], 'ok'>, string> = {
	invalid: 'Email ou senha inválidos.',
	limited: 'Muitas tentativas. Tente de novo em alguns minutos.',
	unavailable: 'A API não respondeu. Tente de novo em instantes.'
};
