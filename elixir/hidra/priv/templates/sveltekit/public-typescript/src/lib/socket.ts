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
// O token com que cada conexão abriu (token trocado abre conexão nova) e as conexões com uma
// conferência da sessão em andamento.
const tokens = new WeakMap<Socket, string | null>();
const checking = new WeakSet<Socket>();

/**
 * O socket do backend (`/socket`), com o token do login. Chamadas ao mesmo tempo esperam a mesma
 * conexão. Depois de uma queda de rede, o phoenix.js reconecta sozinho, com espera crescente; quando
 * o servidor fecha a conexão normalmente (código 1000), não. Trocar o token reconecta com o novo;
 * apagar (logout) desconecta.
 *
 * Sessão encerrada no servidor volta ao login: resposta `session_expired` de um canal, ou o socket
 * fechado com o token recusado pela API (logout em outra aba, revogação). Falha para conferir a
 * sessão (`session_unavailable`, API fora, 503) mantém o token. Só a sessão da conexão atual é
 * encerrada: resposta atrasada de uma conexão antiga, ou de um token que outra aba já trocou, não
 * apaga o token novo.
 */
export function connectSocket(): Promise<Socket> {
	connecting ??= open();
	return connecting;
}

async function open(): Promise<Socket> {
	token = await getToken();
	const opened = token;
	const current = new Socket(socketUrl, { params: () => ({ token: opened ?? '' }) });
	socket = current;
	tokens.set(current, opened);

	// O servidor fecha o socket no logout (código 1000, e o phoenix.js não reconecta); uma
	// reconexão recusada dá erro, sem dizer o motivo. Nos dois casos, a API diz se o token ainda
	// vale. Fechamento pedido pelo próprio app (logout, token trocado) não conta: aí o socket já
	// não é o atual.
	const check = () => {
		if (socket === current) void checkSession(current);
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
	const owner = await connectSocket();
	const channel = owner.channel(`rpc:${topic}`, {});
	const onMessage = channel.onMessage.bind(channel);

	// Só a resposta de um `join` ou comando (`phx_reply`) encerra a sessão, e só a desta conexão.
	channel.onMessage = (event: string, payload: unknown, ref: unknown): unknown => {
		if (event === 'phx_reply' && sessionExpired(payload)) void expire(owner);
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

/**
 * A sessão da conexão não vale mais: apaga o token (o socket se desconecta) e volta ao login. Antes
 * confere que a conexão ainda é a atual e que o token guardado ainda é o dela (outra aba pode ter
 * entrado com outro).
 */
async function expire(owner: Socket): Promise<void> {
	if (expiring || socket !== owner) return;
	expiring = true;

	try {
		const stored = await getToken();
		if (socket !== owner || stored !== tokens.get(owner)) return;
		await clearToken();
		await invalidate('hidra:session');
		await goto(resolve('/login'));
	} finally {
		expiring = false;
	}
}

/** Socket fechado: só o 401 da API para o token desta conexão encerra a sessão; API fora mantém. */
async function checkSession(current: Socket): Promise<void> {
	const opened = tokens.get(current);
	if (!opened || checking.has(current)) return;
	checking.add(current);

	try {
		if ((await fetchSession(opened)).kind === 'invalid') await expire(current);
	} finally {
		checking.delete(current);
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
