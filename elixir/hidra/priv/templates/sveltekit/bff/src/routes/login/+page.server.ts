import { fail, redirect } from '@sveltejs/kit';
import { dev } from '$app/env';
import { tokenCookie } from '#lib/server/config.js';
import { signIn } from '#lib/server/auth.js';
import type { Actions, PageServerLoad } from './$types';

/** Campo de texto do formulário (um campo de arquivo vira texto vazio). */
function text(form: FormData, name: string): string {
	const value = form.get(name);
	return typeof value === 'string' ? value : '';
}

export const load: PageServerLoad = ({ locals }) => {
	if (locals.session) redirect(303, '/');
};

export const actions = {
	default: async ({ request, cookies }) => {
		const form = await request.formData();
		const email = text(form, 'email');
		const password = text(form, 'password');
		const token = await signIn(email, password);

		if (!token) return fail(400, { email, error: 'Email ou senha inválidos.' });

		cookies.set(tokenCookie, token, {
			path: '/',
			httpOnly: true,
			sameSite: 'lax',
			secure: !dev,
			maxAge: 60 * 60 * 24 * 14
		});

		redirect(303, '/');
	}
} satisfies Actions;
