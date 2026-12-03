import type { Session } from '#lib/session.js';

/** Se a sessão tem a permissão (as efetivas, já calculadas pelo backend). Só decide o que aparece. */
export function can(session: Session | null, permission: string): boolean {
	return session?.permissions.includes(permission) ?? false;
}
