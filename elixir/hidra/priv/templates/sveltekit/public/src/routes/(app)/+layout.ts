import { error, redirect } from '@sveltejs/kit';
import type { LayoutLoad } from './$types';

/**
 * Área segura: API fora do ar é erro 503 (o token fica); sem sessão, volta para o login. Só decide
 * a navegação; quem autoriza é o backend.
 */
export const load: LayoutLoad = async ({ parent }) => {
	const { session, unavailable } = await parent();
	if (unavailable) error(503, 'A API não respondeu. Tente de novo em instantes.');
	if (!session) redirect(303, '/login');
	return { session };
};
