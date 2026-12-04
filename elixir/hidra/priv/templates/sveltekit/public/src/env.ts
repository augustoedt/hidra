import { defineEnvVars } from '@sveltejs/kit/env';

export const variables = defineEnvVars({
	API_URL: {
		public: true,
		static: true,
		description: 'URL do backend Phoenix (api/), embutida no build. A origem do front entra em cors_origins.',
		schema: (value) => value ?? 'http://localhost:4000'
	}
});
