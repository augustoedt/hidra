import { beforeEach, describe, expect, it, vi } from 'vitest';

type Reply = 'ok' | 'error' | 'timeout';

/**
 * Socket falso do phoenix.js: guarda as instâncias, a resposta do `join` e o motivo do erro. Como
 * no phoenix.js, toda resposta passa pelo `onMessage` do canal antes dos `receive`.
 */
const fake = vi.hoisted(() => {
	const state = {
		sockets: [] as FakeSocket[],
		reply: 'ok' as 'ok' | 'error' | 'timeout',
		reason: 'motivo' as unknown
	};

	class FakeChannel {
		// (evento, payload, ref): devolve o payload, como o phoenix.js.
		onMessage(...args: [string, unknown, string]) {
			return args[1];
		}
		join() {
			const status = state.reply;
			const response = status === 'error' ? state.reason : {};
			if (status !== 'timeout') this.onMessage('phx_reply', { status, response }, '1');

			const push = {
				receive(expected: string, callback: (reason?: unknown) => void) {
					if (expected === status) callback(response);
					return push;
				}
			};
			return push;
		}
	}

	class FakeSocket {
		connected = false;
		errorCallbacks: (() => void)[] = [];
		closeCallbacks: (() => void)[] = [];
		channels: FakeChannel[] = [];
		constructor(
			public url: string,
			public opts: { params: () => { token: string } }
		) {
			state.sockets.push(this);
		}
		onError(callback: () => void) {
			this.errorCallbacks.push(callback);
		}
		onClose(callback: () => void) {
			this.closeCallbacks.push(callback);
		}
		connect() {
			this.connected = true;
		}
		disconnect() {
			this.connected = false;
		}
		channel() {
			const channel = new FakeChannel();
			this.channels.push(channel);
			return channel;
		}
	}

	return { state, FakeSocket };
});

const navigation = vi.hoisted(() => ({ goto: vi.fn(), invalidate: vi.fn() }));
const api = vi.hoisted(() => ({ fetchSession: vi.fn() }));

vi.mock('phoenix', () => ({ Socket: fake.FakeSocket }));
vi.mock('$app/navigation', () => navigation);
vi.mock('$app/paths', () => ({ resolve: (path: string) => path }));
vi.mock('#lib/auth/api.js', () => api);
vi.mock('#lib/config.js', () => ({ apiUrl: 'http://api.test', socketUrl: 'ws://api.test/socket' }));

// Cada teste carrega os módulos de novo (o socket é estado do módulo).
async function load(reply: Reply = 'ok', reason: unknown = 'motivo') {
	vi.resetModules();
	fake.state.sockets.length = 0;
	fake.state.reply = reply;
	fake.state.reason = reason;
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
	navigation.goto.mockReset();
	navigation.invalidate.mockReset();
	api.fetchSession.mockReset();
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

describe('sessão encerrada no servidor', () => {
	it('session_expired apaga o token e volta ao login', async () => {
		const { token, socket } = await load('error', { reason: 'session_expired' });

		await expect(socket.rpcChannel()).rejects.toThrow('session_expired');
		await vi.waitFor(() => expect(navigation.goto).toHaveBeenCalledWith('/login'));
		expect(await token.getToken()).toBeNull();
		expect(navigation.invalidate).toHaveBeenCalledWith('hidra:session');
	});

	it('session_unavailable mantém o token e não navega', async () => {
		const { token, socket } = await load('error', { reason: 'session_unavailable' });

		await expect(socket.rpcChannel()).rejects.toThrow('session_unavailable');
		expect(await token.getToken()).toBe('a');
		expect(navigation.goto).not.toHaveBeenCalled();
	});

	it('socket caído com o token recusado pela API (401) volta ao login', async () => {
		api.fetchSession.mockResolvedValue({ kind: 'invalid' });
		const { token, socket } = await load();
		await socket.connectSocket();

		fake.state.sockets[0].errorCallbacks.forEach((callback) => callback());
		await vi.waitFor(() => expect(navigation.goto).toHaveBeenCalledWith('/login'));
		expect(api.fetchSession).toHaveBeenCalledWith('a');
		expect(await token.getToken()).toBeNull();
	});

	it('socket fechado pelo servidor (logout em outra aba) com o token recusado volta ao login', async () => {
		api.fetchSession.mockResolvedValue({ kind: 'invalid' });
		const { token, socket } = await load();
		await socket.connectSocket();

		// Como o phoenix.js com código 1000: fecha, sem erro e sem reconectar.
		fake.state.sockets[0].closeCallbacks.forEach((callback) => callback());
		await vi.waitFor(() => expect(navigation.goto).toHaveBeenCalledWith('/login'));
		expect(await token.getToken()).toBeNull();
	});

	it('fechamento pedido pelo próprio app não consulta a API', async () => {
		const { token, socket } = await load();
		await socket.connectSocket();
		const closed = fake.state.sockets[0];

		await token.clearToken();
		closed.closeCallbacks.forEach((callback) => callback());
		expect(api.fetchSession).not.toHaveBeenCalled();
		expect(navigation.goto).not.toHaveBeenCalled();
	});

	it('401 atrasado da conexão antiga não apaga o token novo, nem trava a conferência da nova', async () => {
		let answer: (value: { kind: string }) => void = () => {};
		api.fetchSession.mockImplementationOnce(() => new Promise((resolve) => (answer = resolve)));
		const { token, socket } = await load();
		await socket.connectSocket();
		const old = fake.state.sockets[0];

		old.closeCallbacks.forEach((callback) => callback());
		expect(api.fetchSession).toHaveBeenCalledWith('a');

		// A pessoa entra de novo (token b) antes de a API responder sobre o token a.
		await token.setToken('b');
		await vi.waitFor(() => expect(fake.state.sockets).toHaveLength(2));
		api.fetchSession.mockResolvedValue({ kind: 'ok' });
		fake.state.sockets[1].closeCallbacks.forEach((callback) => callback());
		await vi.waitFor(() => expect(api.fetchSession).toHaveBeenCalledWith('b'));

		answer({ kind: 'invalid' });
		await new Promise((resolve) => setTimeout(resolve, 0));
		expect(await token.getToken()).toBe('b');
		expect(navigation.goto).not.toHaveBeenCalled();
	});

	it('session_expired da sessão antiga não apaga o token que outra aba gravou', async () => {
		const { token, socket } = await load('error', { reason: 'session_expired' });
		await socket.connectSocket();

		// Outra aba entrou com outro token (grava direto no armazenamento).
		localStorage.setItem('hidra_token', 'b');
		await expect(socket.rpcChannel()).rejects.toThrow('session_expired');
		await new Promise((resolve) => setTimeout(resolve, 0));

		expect(await token.getToken()).toBe('b');
		expect(navigation.goto).not.toHaveBeenCalled();
	});

	it('evento comum com o formato de session_expired não encerra a sessão', async () => {
		const { token, socket } = await load();
		const channel = await socket.rpcChannel();

		channel.onMessage('notice', { status: 'error', response: { reason: 'session_expired' } }, '9');
		await new Promise((resolve) => setTimeout(resolve, 0));

		expect(await token.getToken()).toBe('a');
		expect(navigation.goto).not.toHaveBeenCalled();
	});

	it('socket caído com a API fora mantém o token', async () => {
		api.fetchSession.mockResolvedValue({ kind: 'unavailable' });
		const { token, socket } = await load();
		await socket.connectSocket();

		fake.state.sockets[0].errorCallbacks.forEach((callback) => callback());
		await vi.waitFor(() => expect(api.fetchSession).toHaveBeenCalled());
		expect(await token.getToken()).toBe('a');
		expect(navigation.goto).not.toHaveBeenCalled();
	});
});
