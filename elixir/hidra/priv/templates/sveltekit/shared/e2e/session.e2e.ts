import { expect, test } from '@playwright/test';

const email = process.env.E2E_EMAIL ?? '';
const password = process.env.E2E_PASSWORD ?? '';

test.skip(!email || !password, 'defina E2E_EMAIL e E2E_PASSWORD (conta de dev no api/priv/repo/seeds.exs)');

test('sem sessão, a área segura vai para o login', async ({ page }) => {
	await page.goto('/');
	await expect(page).toHaveURL(/\/login/);
});

test('senha errada mostra o erro', async ({ page }) => {
	await page.goto('/login');
	await page.getByLabel('Email').fill(email);
	await page.getByLabel('Senha').fill('senha-errada');
	await page.getByRole('button', { name: 'Entrar' }).click();

	await expect(page.getByText('Email ou senha inválidos.')).toBeVisible();
});

test('login abre o painel com a conta; logout volta ao login e fecha a área segura', async ({
	page
}) => {
	await page.goto('/login');
	await page.getByLabel('Email').fill(email);
	await page.getByLabel('Senha').fill(password);
	await page.getByRole('button', { name: 'Entrar' }).click();

	await expect(page.getByRole('heading', { name: 'Painel' })).toBeVisible();
	await expect(page.getByText(email).first()).toBeVisible();

	await page.getByRole('button', { name: 'Sair' }).click();
	await expect(page).toHaveURL(/\/login/);

	await page.goto('/');
	await expect(page).toHaveURL(/\/login/);
});
