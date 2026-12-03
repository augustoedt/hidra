import { defineEnvVars } from '@sveltejs/kit/env';

export const variables = defineEnvVars({
	API_URL: {
		description: 'URL do backend Phoenix (api/).',
		schema: (value) => value ?? 'http://localhost:4000'
	}
});
