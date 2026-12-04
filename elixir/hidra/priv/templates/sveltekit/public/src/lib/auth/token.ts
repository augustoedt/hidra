/**
 * Onde o token do login fica no cliente (modo public). O padrão é o `localStorage`; um app
 * Capacitor troca por um armazenamento seguro chamando `useTokenStore` antes do primeiro uso:
 *
 *     useTokenStore({ get: ..., set: ..., clear: ... });
 */
export interface TokenStore {
	get(): Promise<string | null>;
	set(token: string): Promise<void>;
	clear(): Promise<void>;
}

const key = 'hidra_token';

const localStore: TokenStore = {
	get: () => Promise.resolve(read()),
	set: (token) => Promise.resolve(write(token)),
	clear: () => Promise.resolve(write(null))
};

let store: TokenStore = localStore;
const clearedListeners = new Set<() => void>();

/** Troca o armazenamento do token (ponto único de troca). */
export function useTokenStore(custom: TokenStore): void {
	store = custom;
}

export const getToken = (): Promise<string | null> => store.get();
export const setToken = (token: string): Promise<void> => store.set(token);

/** Apaga o token e avisa quem depende dele (o socket se desconecta). */
export async function clearToken(): Promise<void> {
	await store.clear();
	clearedListeners.forEach((listener) => listener());
}

/** Chamado quando o token é apagado (logout ou token que deixou de valer). */
export function onTokenCleared(listener: () => void): () => void {
	clearedListeners.add(listener);
	return () => clearedListeners.delete(listener);
}

function read(): string | null {
	try {
		return localStorage.getItem(key);
	} catch {
		return null;
	}
}

function write(token: string | null): void {
	try {
		if (token) localStorage.setItem(key, token);
		else localStorage.removeItem(key);
	} catch {
		// Sem armazenamento (aba privada, bloqueio): o login vale só até recarregar.
	}
}
