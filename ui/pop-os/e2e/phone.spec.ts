import { expect, test, type Page } from '@playwright/test';

// Téléphone (pop_phone) en mode démo : déverrouiller, SMS, appel simulé, photo, virement, service.
// La page phone.html est servie par le même serveur de développement que la tablette ; les textes Lua n'y sont pas
// chargés : les textes propres au téléphone s'affichent par leur clé, ceux des applis partagées en français.

async function calls(page: Page, name: string): Promise<Array<{ name: string; data: unknown }>> {
  return page.evaluate((n) => ((window as unknown as { __phoneCalls?: Array<{ name: string; data: unknown }> }).__phoneCalls ?? []).filter((c) => c.name === n), name);
}

async function send(page: Page, action: string, data: unknown): Promise<void> {
  await page.evaluate(([a, d]) => window.postMessage({ action: a, data: d }, '*'), [action, data] as const);
}

test.describe('Téléphone', () => {
  test('déverrouiller puis ouvrir Messages et envoyer un SMS', async ({ page }) => {
    await page.goto('/phone.html?scene=lock');
    await page.locator('[data-lock]').click();
    await expect(page.locator('[data-home]')).toBeVisible();
    await page.locator('.pp-dock [data-app-icon="messages"]').click();
    await page.locator('[data-thread="555-0187"]').click();
    await page.getByLabel('Message', { exact: true }).fill('Bien reçu');
    await page.getByRole('button', { name: 'Envoyer' }).click();
    await expect.poll(async () => (await calls(page, 'messages:send')).length).toBeGreaterThan(0);
    await expect(page.getByText('Bien reçu')).toBeVisible();
  });

  test('appel simulé : sonnerie, décrocher, raccrocher', async ({ page }) => {
    await page.goto('/phone.html?scene=call');
    await expect(page.locator('[data-call="incoming"]')).toBeVisible();
    await page.getByRole('button', { name: 'Accepter' }).click();
    await expect(page.locator('[data-call="active"]')).toBeVisible();
    await page.getByRole('button', { name: 'Raccrocher' }).click();
    await expect.poll(async () => (await calls(page, 'phone:hangup')).length).toBe(1);
    await send(page, 'phone:close', {});
    await expect(page.locator('[data-phone]')).toHaveCount(0);
  });

  test('photo : galerie, favori', async ({ page }) => {
    await page.goto('/phone.html?scene=photos');
    await page.getByRole('button', { name: /^Photo \d+$/ }).first().click();
    await page.getByRole('button', { name: 'Favori', exact: true }).click();
    await expect.poll(async () => (await calls(page, 'photos:favorite')).length).toBe(1);
  });

  test('virement et appel de service', async ({ page }) => {
    await page.goto('/phone.html?scene=bank');
    await page.getByLabel('bank_to').fill('5550187');
    await page.getByLabel('bank_amount').fill('250');
    await page.getByRole('button', { name: 'bank_send' }).click();
    await page.getByRole('button', { name: 'confirm' }).click();
    await expect.poll(async () => (await calls(page, 'bank:transfer'))[0]?.data).toEqual({ to: '555-0187', amount: 250 });
    await page.goto('/phone.html?scene=services');
    await page.locator('[data-service="police"]').click();
    await page.getByRole('button', { name: 'service_send' }).click();
    await expect.poll(async () => (await calls(page, 'services:call'))[0]?.data).toMatchObject({ id: 'police' });
  });
});
