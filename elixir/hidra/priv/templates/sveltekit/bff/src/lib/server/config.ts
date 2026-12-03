import { API_URL } from '$app/env/private';

/** URL do backend Phoenix (`src/env.ts`). Só o servidor do SvelteKit fala com ele (modo bff, ADR 0004). */
export const apiUrl: string = API_URL;

/** Cookie httpOnly com o token do login. */
export const tokenCookie = 'hidra_token';
