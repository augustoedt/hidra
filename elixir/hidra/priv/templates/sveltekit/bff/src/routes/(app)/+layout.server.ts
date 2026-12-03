import { redirect } from '@sveltejs/kit';
import type { LayoutServerLoad } from './$types';

/** Área segura: sem sessão, volta para o login. */
export const load: LayoutServerLoad = ({ locals }) => {
	if (!locals.session) redirect(303, '/login');
	return { session: locals.session };
};
