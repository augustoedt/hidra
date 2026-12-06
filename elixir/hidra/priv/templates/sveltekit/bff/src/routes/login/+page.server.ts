import { fail, redirect } from '@sveltejs/kit';
import { dev } from '$app/env';
import { tokenCookie } from '#lib/server/config.js';
import { signIn } from '#lib/server/auth.js';
import { signInMessages } from '#lib/session.js';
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
		const result = await signIn(email, password);

		if (result.kind !== 'ok') {
			const status = result.kind === 'limited' ? 429 : result.kind === 'unavailable' ? 503 : 400;
			return fail(status, { email, error: signInMessages[result.kind] });
		}

		cookies.set(tokenCookie, result.token, {
			path: '/',
			httpOnly: true,
			sameSite: 'lax',
			secure: !dev,
			maxAge: 60 * 60 * 24 * 14
		});

		redirect(303, '/');
	}
} satisfies Actions;
