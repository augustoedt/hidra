import { redirect } from '@sveltejs/kit';
import { tokenCookie } from '#lib/server/config.js';
import { signOut } from '#lib/server/auth.js';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = () => redirect(303, '/');

export const actions = {
	/**
	 * Sai deste aparelho sempre (apaga o cookie). Se a API não confirmou a revogação, o login avisa:
	 * o token pode seguir valendo até vencer.
	 */
	default: async ({ cookies }) => {
		const token = cookies.get(tokenCookie);
		const revoked = token ? await signOut(token) : true;
		cookies.delete(tokenCookie, { path: '/' });
		redirect(303, revoked ? '/login' : '/login?saida=incompleta');
	}
} satisfies Actions;
