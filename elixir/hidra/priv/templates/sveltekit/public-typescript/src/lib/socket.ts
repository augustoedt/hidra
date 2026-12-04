import { Socket, type Channel } from 'phoenix';
import { socketUrl } from '#lib/config.js';
import { getToken, onTokenCleared } from '#lib/auth/token.js';

let socket: Socket | null = null;

/**
 * O socket do backend (`/socket`), com o token do login. O phoenix.js reconecta sozinho, com
 * espera crescente; cada reconexão relê o token. O logout (token apagado) desconecta.
 */
export async function connectSocket(): Promise<Socket> {
	if (socket) return socket;

	const token = (await getToken()) ?? '';
	socket = new Socket(socketUrl, { params: () => ({ token }) });
	socket.connect();
	return socket;
}

export function disconnectSocket(): void {
	socket?.disconnect();
	socket = null;
}

/**
 * Canal do RPC (`rpc:<tópico>`) já conectado, para as funções `...Channel` do ash_typescript:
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
			.receive('error', (reason: unknown) => reject(new Error(String(reason))));
	});
}

onTokenCleared(disconnectSocket);
