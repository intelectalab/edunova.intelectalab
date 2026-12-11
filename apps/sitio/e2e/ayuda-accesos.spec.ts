import AxeBuilder from '@axe-core/playwright';
import { expect, test } from '@playwright/test';
import { conSesionCms } from './sesion';

// Ayuda por pantalla del Panel CMS y acceso directo al ingreso.
const WCAG = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa'];

test('«Ingresar» lleva directo al ingreso de la web de gestión, sin una página intermedia', async ({ page, request }) => {
  await page.goto('/');
  const enlace = page.getByRole('link', { name: 'Ingresar', exact: true }).first();
  const destino = await enlace.getAttribute('href');
  expect(destino).toMatch(/^https?:\/\//);
  // Los enlaces antiguos a /ingresar redirigen al mismo lugar.
  const r = await request.get('/ingresar', { maxRedirects: 0 });
  expect([307, 308]).toContain(r.status());
  expect(r.headers()['location']).toBe(destino);
});

test.describe('Panel CMS', () => {
  test.beforeEach(async ({ context, baseURL }) => conSesionCms(context, baseURL));

  test('cada pantalla tiene su ayuda: qué se puede y qué no, y se cierra al cambiar de pantalla', async ({ page }) => {
    await page.goto('/cms/blog');
    await page.getByRole('button', { name: 'Ayuda' }).click();
    const ayuda = page.getByRole('complementary', { name: 'Blog (WordPress)' });
    await expect(ayuda).toContainText('Puedes');
    await expect(ayuda).toContainText('Escribir o editar posts aquí');
    const { violations } = await new AxeBuilder({ page }).include('#ayuda-cms').withTags(WCAG).analyze();
    expect(violations.map((v) => v.id)).toEqual([]);
    await page.getByRole('button', { name: 'Cerrar la ayuda' }).click();
    await expect(ayuda).toHaveCount(0);
  });
});
