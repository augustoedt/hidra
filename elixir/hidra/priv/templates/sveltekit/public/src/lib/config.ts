import { API_URL } from '$app/env/public';

/** URL do backend Phoenix (`src/env.ts`), embutida no build (modo public, ADR 0025). */
export const apiUrl: string = API_URL;

/** A mesma URL em ws:// ou wss://, para o socket. */
export const socketUrl: string = `${apiUrl.replace(/^http/, 'ws')}/socket`;
