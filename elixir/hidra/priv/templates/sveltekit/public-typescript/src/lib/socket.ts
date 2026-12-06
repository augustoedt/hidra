import { Socket, type Channel } from 'phoenix';
import { socketUrl } from '#lib/config.js';
import { getToken, onTokenChanged } from '#lib/auth/token.js';

let token: string | null = null;
let socket: Socket | null = null;
let connecting: Promise<Socket> | null = null;

/**
 * O socket do backend (`/socket`), com o token do login. Chamadas ao mesmo tempo esperam a mesma
 * conexão. O phoenix.js reconecta sozinho, com espera crescente, e cada (re)conexão manda o token
 * atual. Trocar o token reconecta com o novo; apagar (logout) desconecta.
 */
export function connectSocket(): Promise<Socket> {
	connecting ??= open();
	return connecting;
}

async function open(): Promise<Socket> {
	token = await getToken();
	socket = new Socket(socketUrl, { params: () => ({ token: token ?? '' }) });
	socket.connect();
	return socket;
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
 */
export async function rpcChannel(topic = 'main'): Promise<Channel> {
	const channel = (await connectSocket()).channel(`rpc:${topic}`, {});

	return new Promise((resolve, reject) => {
		channel
			.join()
			.receive('ok', () => resolve(channel))
			.receive('error', (reason: unknown) => reject(new Error(`canal recusado: ${String(reason)}`)))
			.receive('timeout', () => reject(new Error('o canal não respondeu')));
	});
}

// O servidor guarda a conta do socket na conexão: token novo pede conexão nova.
onTokenChanged((next) => {
	if (next === token) return;
	token = next;
	const connected = socket !== null;
	disconnectSocket();
	if (next && connected) void connectSocket();
});
