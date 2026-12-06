/**
 * Onde o token do login fica no cliente (modo public). O padrão é o `localStorage`, com uma cópia
 * em memória: sem `localStorage` (aba privada, bloqueio) o login vale até recarregar a página. Um
 * app Capacitor troca por um armazenamento seguro chamando `useTokenStore` antes do primeiro uso:
 *
 *     useTokenStore({ get: ..., set: ..., clear: ... });
 */
export interface TokenStore {
	get(): Promise<string | null>;
	set(token: string): Promise<void>;
	clear(): Promise<void>;
}

const key = 'hidra_token';
let memory: string | null = null;

const localStore: TokenStore = {
	get: () => Promise.resolve(read()),
	set: (token) => Promise.resolve(write(token)),
	clear: () => Promise.resolve(write(null))
};

let store: TokenStore = localStore;
const listeners = new Set<(token: string | null) => void>();

/** Troca o armazenamento do token (ponto único de troca). */
export function useTokenStore(custom: TokenStore): void {
	store = custom;
}

export const getToken = (): Promise<string | null> => store.get();

/** Guarda o token e avisa quem depende dele (o socket reconecta com o novo). */
export async function setToken(token: string): Promise<void> {
	await store.set(token);
	listeners.forEach((listener) => listener(token));
}

/** Apaga o token e avisa quem depende dele (o socket se desconecta). */
export async function clearToken(): Promise<void> {
	await store.clear();
	listeners.forEach((listener) => listener(null));
}

/** Chamado a cada troca do token: o novo, ou `null` quando foi apagado (logout, token inválido). */
export function onTokenChanged(listener: (token: string | null) => void): () => void {
	listeners.add(listener);
	return () => listeners.delete(listener);
}

function read(): string | null {
	try {
		return localStorage.getItem(key) ?? memory;
	} catch {
		return memory;
	}
}

function write(token: string | null): void {
	memory = token;

	try {
		if (token) localStorage.setItem(key, token);
		else localStorage.removeItem(key);
	} catch {
		// Sem `localStorage`: o token fica só em memória, até recarregar a página.
	}
}
