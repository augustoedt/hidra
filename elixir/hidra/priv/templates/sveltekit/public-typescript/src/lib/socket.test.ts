import { beforeEach, describe, expect, it, vi } from 'vitest';

type Reply = 'ok' | 'error' | 'timeout';

/** Socket falso do phoenix.js: guarda as instâncias e a resposta que o canal vai dar. */
const fake = vi.hoisted(() => {
	const state = { sockets: [] as FakeSocket[], reply: 'ok' as 'ok' | 'error' | 'timeout' };

	class FakeSocket {
		connected = false;
		constructor(
			public url: string,
			public opts: { params: () => { token: string } }
		) {
			state.sockets.push(this);
		}
		connect() {
			this.connected = true;
		}
		disconnect() {
			this.connected = false;
		}
		channel() {
			const push = {
				receive(status: string, callback: (reason?: unknown) => void) {
					if (status === state.reply) callback('motivo');
					return push;
				}
			};
			return { join: () => push };
		}
	}

	return { state, FakeSocket };
});

vi.mock('phoenix', () => ({ Socket: fake.FakeSocket }));
vi.mock('#lib/config.js', () => ({ apiUrl: 'http://api.test', socketUrl: 'ws://api.test/socket' }));

// Cada teste carrega os módulos de novo (o socket é estado do módulo).
async function load(reply: Reply = 'ok') {
	vi.resetModules();
	fake.state.sockets.length = 0;
	fake.state.reply = reply;
	const token = await import('#lib/auth/token.js');
	await token.setToken('a');
	return { token, socket: await import('./socket.js') };
}

beforeEach(() => {
	const data = new Map<string, string>();
	vi.stubGlobal('localStorage', {
		getItem: (key: string) => data.get(key) ?? null,
		setItem: (key: string, value: string) => void data.set(key, value),
		removeItem: (key: string) => void data.delete(key)
	});
});

describe('socket', () => {
	it('chamadas ao mesmo tempo usam uma conexão só', async () => {
		const { socket } = await load();
		const [first, second] = await Promise.all([socket.connectSocket(), socket.connectSocket()]);

		expect(first).toBe(second);
		expect(fake.state.sockets).toHaveLength(1);
	});

	it('trocar o token reconecta com o novo; apagar desconecta', async () => {
		const { token, socket } = await load();
		await socket.connectSocket();
		expect(fake.state.sockets[0].opts.params()).toEqual({ token: 'a' });

		await token.setToken('b');
		await vi.waitFor(() => expect(fake.state.sockets).toHaveLength(2));
		expect(fake.state.sockets[0].connected).toBe(false);
		expect(fake.state.sockets[1].opts.params()).toEqual({ token: 'b' });

		await token.clearToken();
		expect(fake.state.sockets[1].connected).toBe(false);
	});

	it('canal recusado ou sem resposta rejeita a promessa', async () => {
		const refused = await load('error');
		await expect(refused.socket.rpcChannel()).rejects.toThrow('canal recusado');

		const silent = await load('timeout');
		await expect(silent.socket.rpcChannel()).rejects.toThrow('o canal não respondeu');
	});
});
