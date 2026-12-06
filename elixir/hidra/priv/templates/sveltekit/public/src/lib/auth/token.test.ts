import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';

// Cada teste importa o módulo de novo: o token em memória não vaza entre eles.
async function load() {
	vi.resetModules();
	return import('./token.js');
}

function stubStorage() {
	const data = new Map<string, string>();
	vi.stubGlobal('localStorage', {
		getItem: (key: string) => data.get(key) ?? null,
		setItem: (key: string, value: string) => void data.set(key, value),
		removeItem: (key: string) => void data.delete(key)
	});
	return data;
}

function blockStorage() {
	const blocked = () => {
		throw new DOMException('bloqueado', 'SecurityError');
	};
	vi.stubGlobal('localStorage', { getItem: blocked, setItem: blocked, removeItem: blocked });
}

beforeEach(() => vi.unstubAllGlobals());
afterEach(() => vi.unstubAllGlobals());

describe('token', () => {
	it('guarda e apaga no localStorage', async () => {
		const data = stubStorage();
		const { clearToken, getToken, setToken } = await load();

		await setToken('a');
		expect(data.get('hidra_token')).toBe('a');
		expect(await getToken()).toBe('a');

		await clearToken();
		expect(await getToken()).toBeNull();
	});

	it('com o localStorage bloqueado, o login vale em memória até recarregar', async () => {
		blockStorage();
		const { clearToken, getToken, setToken } = await load();

		await setToken('a');
		expect(await getToken()).toBe('a');

		await clearToken();
		expect(await getToken()).toBeNull();
	});

	it('avisa cada troca: o token novo, ou null ao apagar', async () => {
		stubStorage();
		const { clearToken, onTokenChanged, setToken } = await load();
		const seen: (string | null)[] = [];
		onTokenChanged((token) => seen.push(token));

		await setToken('a');
		await setToken('b');
		await clearToken();
		expect(seen).toEqual(['a', 'b', null]);
	});
});
