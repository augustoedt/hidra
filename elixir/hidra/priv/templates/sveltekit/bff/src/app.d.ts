import type { Session } from '#lib/session.js';

declare global {
	namespace App {
		interface Locals {
			/** Token do login, lido do cookie httpOnly; o navegador nunca o vê (ADR 0004). */
			token: string | null;
			/** Sessão relida do backend a cada requisição (`GET /api/session`). */
			session: Session | null;
			/** A API não respondeu: a sessão é desconhecida, e o cookie fica. */
			unavailable: boolean;
		}
		interface PageState {
			/** Logout sem a revogação confirmada pela API (o login avisa). */
			signOut?: 'incomplete';
		}
	}
}

export {};
