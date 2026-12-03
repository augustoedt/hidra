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
