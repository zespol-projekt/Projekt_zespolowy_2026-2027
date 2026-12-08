import { readFile } from 'node:fs/promises';
import { expect, test } from '@playwright/test';
import { AUTH_URL, mockMap } from './map-fixture';

const listId = 'aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa';
const group = { id: 17, name: 'Jabłka żółte', unit: 'g' };
const item = { id: 'bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb', list_id: listId, group_id: 17,
  quantity: 500.25, unit: 'g', selected_product_id: null, selected_product: null, extra_store_ids: [], group };

test('eksport pobiera UTF-8 identyczny ze schowkiem i blokuje pustą listę', async ({ page, context }, info) => {
  await context.grantPermissions(['clipboard-read', 'clipboard-write']);
  await mockMap(page);
  let empty = false;
  await page.route(`${AUTH_URL}/rest/v1/shopping_lists?**`, route => route.fulfill({ json: [{ id: listId, name: 'Zakupy', updated_at: '2026-12-08T10:00:00Z' }] }));
  await page.route(`${AUTH_URL}/rest/v1/shopping_list_items?**`, route => route.fulfill({ json: empty ? [] : [item] }));
  await page.setViewportSize({ width: 320, height: 740 });
  await page.goto('/cart/list');
  await page.getByRole('button', { name: 'Eksportuj listę', exact: true }).click();
  const copy = page.getByRole('button', { name: 'Kopiuj do schowka', exact: true });
  await expect(copy).toBeEnabled();
  await copy.click();
  await expect(page.getByText('Skopiowano listę do schowka.', { exact: true })).toBeVisible();
  const copied = await page.evaluate(() => navigator.clipboard.readText());
  expect(copied).toBe('Jabłka żółte — 500,25 g');
  const downloadEvent = page.waitForEvent('download');
  await page.getByRole('button', { name: 'Zapisz jako .txt', exact: true }).click();
  const download = await downloadEvent;
  expect(download.suggestedFilename()).toMatch(/^Zakupy-\d+\.txt$/);
  const bytes = await readFile((await download.path())!);
  expect(bytes.toString('utf8')).toBe(copied);
  await page.screenshot({ path: info.outputPath('export-mobile.png'), fullPage: true });
  empty = true;
  await page.reload();
  await page.getByRole('button', { name: 'Eksportuj listę', exact: true }).click();
  await expect(copy).toBeDisabled();
  await expect(page.getByRole('button', { name: 'Zapisz jako .txt', exact: true })).toBeDisabled();
});

test('porównanie pokazuje najtańszą pełną wycenę przed niepełną, szczegóły rozwija na żądanie', async ({ page }, info) => {
  await mockMap(page);
  await page.route(`${AUTH_URL}/rest/v1/shopping_lists?**`, route => route.fulfill({ json: [{ id: listId, name: 'Zakupy', updated_at: '2026-12-08T10:00:00Z' }] }));
  await page.route(`${AUTH_URL}/rest/v1/shopping_list_items?**`, route => route.fulfill({ json: [item] }));
  await page.route(`${AUTH_URL}/rest/v1/rpc/compare_basket`, route => route.fulfill({ json: { version: 2, stores: [
    { store_id: 3, store_name: 'Niepełna', complete: false, available_count: 0, requested_count: 1, total_price: null, items: [] },
    { store_id: 2, store_name: 'Droższa', complete: true, available_count: 1, requested_count: 1, total_price: 8, items: [] },
    { store_id: 1, store_name: 'Tańsza', complete: true, available_count: 1, requested_count: 1, total_price: 5, items: [] },
  ] } }));
  await page.goto('/cart/comparison');
  await expect(page.getByText('5,00 zł · Najtańszy pełny koszyk')).toBeVisible();
  const buttons = page.getByRole('button', { name: /^Pokaż szczegóły:/ });
  await expect(buttons).toHaveCount(3);
  await expect(buttons.nth(0)).toHaveAccessibleName('Pokaż szczegóły: Tańsza');
  await expect(buttons.nth(2)).toHaveAccessibleName('Pokaż szczegóły: Niepełna');
  await expect(page.getByText('O 3,00 zł więcej od najtańszego pełnego koszyka.')).toBeVisible();
  await page.screenshot({ path: info.outputPath('comparison-mobile.png'), fullPage: true });
});

test('lista sklepów respektuje filtry i otwiera wybrany sklep na mapie', async ({ page }, info) => {
  await mockMap(page);
  await page.goto('/stores');
  await page.getByRole('button', { name: 'Lista sklepów', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Pokaż na mapie: Lidl, Łódź, Żółta 1', exact: true })).toBeVisible();
  await page.screenshot({ path: info.outputPath('stores-list-mobile.png'), fullPage: true });
  await page.getByRole('checkbox', { name: /^Lidl,/ }).click();
  await expect(page.getByRole('button', { name: 'Pokaż na mapie: Lidl, Łódź, Żółta 1', exact: true })).toHaveCount(0);
  await page.getByRole('button', { name: 'Pokaż na mapie: Biedronka, Warszawa, Testowa 2', exact: true }).click();
  await expect(page.getByTestId('store-card')).toContainText('Warszawa, Testowa 2');
  await expect(page.getByRole('button', { name: 'Wyznacz trasę', exact: true })).toBeVisible();
});
