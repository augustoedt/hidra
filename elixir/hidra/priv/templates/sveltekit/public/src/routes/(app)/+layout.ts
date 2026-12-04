import { redirect } from '@sveltejs/kit';
import type { LayoutLoad } from './$types';

/** Área segura: sem sessão, volta para o login. Só decide a navegação; quem autoriza é o backend. */
export const load: LayoutLoad = async ({ parent }) => {
	const { session } = await parent();
	if (!session) redirect(303, '/login');
	return { session };
};
