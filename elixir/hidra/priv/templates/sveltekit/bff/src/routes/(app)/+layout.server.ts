import { error, redirect } from '@sveltejs/kit';
import type { LayoutServerLoad } from './$types';

/** Área segura: API fora do ar é erro 503 (o cookie fica); sem sessão, volta para o login. */
export const load: LayoutServerLoad = ({ locals }) => {
	if (locals.unavailable) error(503, 'A API não respondeu. Tente de novo em instantes.');
	if (!locals.session) redirect(303, '/login');
	return { session: locals.session };
};
