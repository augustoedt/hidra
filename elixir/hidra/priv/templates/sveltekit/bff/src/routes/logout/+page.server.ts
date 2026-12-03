import { redirect } from '@sveltejs/kit';
import { tokenCookie } from '#lib/server/config.js';
import { signOut } from '#lib/server/auth.js';
import type { Actions, PageServerLoad } from './$types';

export const load: PageServerLoad = () => redirect(303, '/');

export const actions = {
	default: async ({ cookies }) => {
		const token = cookies.get(tokenCookie);
		if (token) await signOut(token);
		cookies.delete(tokenCookie, { path: '/' });
		redirect(303, '/login');
	}
} satisfies Actions;
