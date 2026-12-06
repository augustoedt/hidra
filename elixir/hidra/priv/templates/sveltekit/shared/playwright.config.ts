import { defineConfig } from '@playwright/test';

/**
 * Testes de ponta a ponta (`e2e/*.e2e.ts`) contra o front com o backend (`api/`) de pé:
 *
 *     bunx playwright install chromium   # uma vez
 *     E2E_EMAIL=... E2E_PASSWORD=... bun run test:e2e
 *
 * A conta de dono de dev está no `api/priv/repo/seeds.exs`. Com `E2E_BASE_URL`, usa um front já
 * rodando; sem ela, faz o build e sobe o preview.
 */
export default defineConfig({
	testMatch: '**/*.e2e.{ts,js}',
	use: { baseURL: process.env.E2E_BASE_URL ?? 'http://localhost:4173' },
	webServer: process.env.E2E_BASE_URL
		? undefined
		: { command: 'bun run build && bun run preview', port: 4173, reuseExistingServer: true }
});
