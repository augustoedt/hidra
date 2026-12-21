import { Socket, type Channel } from 'phoenix';
import { goto, invalidate } from '$app/navigation';
import { resolve } from '$app/paths';
import { socketUrl } from '#lib/config.js';
import { fetchSession } from '#lib/auth/api.js';
import { clearToken, getToken, onTokenChanged } from '#lib/auth/token.js';

let token: string | null = null;
let socket: Socket | null = null;
let connecting: Promise<Socket> | null = null;
let expiring = false;
let checking = false;

/**
 * O socket do backend (`/socket`), com o token do login. Chamadas ao mesmo tempo esperam a mesma
 * conexão. O phoenix.js reconecta sozinho, com espera crescente, e cada (re)conexão manda o token
 * atual. Trocar o token reconecta com o novo; apagar (logout) desconecta.
 *
 * Sessão encerrada no servidor volta ao login: resposta `session_expired` de um canal, ou o socket
 * caído com o token recusado pela API (logout em outra aba, revogação). Falha para conferir a
 * sessão (`session_unavailable`, API fora) mantém o token.
 */
export function connectSocket(): Promise<Socket> {
	connecting ??= open();
	return connecting;
}

async function open(): Promise<Socket> {
	token = await getToken();
	const current = new Socket(socketUrl, { params: () => ({ token: token ?? '' }) });
	socket = current;

	// O servidor fecha o socket no logout (código 1000, e o phoenix.js não reconecta); uma
	// reconexão recusada dá erro, sem dizer o motivo. Nos dois casos, a API diz se o token ainda
	// vale. Fechamento pedido pelo próprio app (logout, token trocado) não conta: aí o socket já
	// não é o atual.
	const check = () => {
		if (socket === current) void checkSession();
	};
	current.onClose(check);
	current.onError(check);
	current.connect();
	return current;
}

export function disconnectSocket(): void {
	socket?.disconnect();
	socket = null;
	connecting = null;
}

/**
 * Canal do RPC (`rpc:<tópico>`) já conectado, para as funções `...Channel` do ash_typescript.
 * Falha (recusa ou sem resposta do servidor) rejeita a promessa:
 *
 *     const channel = await rpcChannel();
 *     listPostsChannel({ channel, fields: ['title'], resultHandler: (result) => ... });
 *
 * Resposta `session_expired` (no `join` ou num comando) apaga o token e volta ao login; o erro
 * ainda chega a quem chamou. `session_unavailable` só chega a quem chamou.
 */
export async function rpcChannel(topic = 'main'): Promise<Channel> {
	const channel = (await connectSocket()).channel(`rpc:${topic}`, {});
	const onMessage = channel.onMessage.bind(channel);

	channel.onMessage = (event: string, payload: unknown, ref: unknown): unknown => {
		if (sessionExpired(payload)) void expire();
		return onMessage(event, payload, ref) as unknown;
	};

	return new Promise((resolve, reject) => {
		channel
			.join()
			.receive('ok', () => resolve(channel))
			.receive('error', (reason: unknown) =>
				reject(new Error(`canal recusado: ${describe(reason)}`))
			)
			.receive('timeout', () => reject(new Error('o canal não respondeu')));
	});
}

function sessionExpired(payload: unknown): boolean {
	const reply = payload as { status?: string; response?: { reason?: string } } | null;
	return reply?.status === 'error' && reply.response?.reason === 'session_expired';
}

function describe(reason: unknown): string {
	const value = reason as { reason?: string } | null;
	return value?.reason ?? String(reason);
}

/** A sessão não vale mais: apaga o token (o socket se desconecta) e volta ao login. */
async function expire(): Promise<void> {
	if (expiring) return;
	expiring = true;

	try {
		await clearToken();
		await invalidate('hidra:session');
		await goto(resolve('/login'));
	} finally {
		expiring = false;
	}
}

/** Socket caído: só o 401 da API encerra a sessão; API fora mantém o token e o phoenix.js insiste. */
async function checkSession(): Promise<void> {
	if (checking || expiring) return;
	checking = true;

	try {
		const current = await getToken();
		if (current && (await fetchSession(current)).kind === 'invalid') await expire();
	} finally {
		checking = false;
	}
}

// O servidor guarda a conta do socket na conexão: token novo pede conexão nova.
onTokenChanged((next) => {
	if (next === token) return;
	token = next;
	const connected = socket !== null;
	disconnectSocket();
	if (next && connected) void connectSocket();
});
