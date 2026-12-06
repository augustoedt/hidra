import { afterEach, describe, expect, it, vi } from 'vitest';

vi.mock('#lib/config.js', () => ({ apiUrl: 'http://api.test', tokenCookie: 'hidra_token' }));

const { fetchSession, signOut } = await import('./api.js');

/** `fetch` falso: devolve o status pedido, ou falha como rede fora do ar. */
function stubFetch(status: number | 'rede') {
	vi.stubGlobal(
		'fetch',
		vi.fn(() =>
			status === 'rede'
				? Promise.reject(new TypeError('fetch failed'))
				: Promise.resolve(new Response(status === 200 ? '{"permissions":[]}' : null, { status }))
		)
	);
}

afterEach(() => vi.unstubAllGlobals());

describe('fetchSession', () => {
	it('200 é sessão válida', async () => {
		stubFetch(200);
		expect((await fetchSession('t')).kind).toBe('ok');
	});

	it('401 é token inválido (a credencial pode ser apagada)', async () => {
		stubFetch(401);
		expect((await fetchSession('t')).kind).toBe('invalid');
	});

	it('503 e rede fora do ar não derrubam a sessão', async () => {
		stubFetch(503);
		expect((await fetchSession('t')).kind).toBe('unavailable');
		stubFetch('rede');
		expect((await fetchSession('t')).kind).toBe('unavailable');
	});
});

describe('signOut', () => {
	it('confirma quando a API revogou, ou o token já não valia', async () => {
		stubFetch(204);
		expect(await signOut('t')).toBe(true);
		stubFetch(401);
		expect(await signOut('t')).toBe(true);
	});

	it('não confirma quando a API falhou', async () => {
		stubFetch(503);
		expect(await signOut('t')).toBe(false);
		stubFetch('rede');
		expect(await signOut('t')).toBe(false);
	});
});
