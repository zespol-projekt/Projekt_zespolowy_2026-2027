import { expect, test, type Page } from '@playwright/test';
import { AUTH_URL, mockMap } from './map-fixture';
import { group, groupItem, single, singleItem, tree } from '../fixtures/catalog-v1';

const lidlOffer = { ...single.offers[0], store: { id: 1, slug: 'lidl', name: 'Lidl' } };
test.use({ viewport: { width: 320, height: 560 }, hasTouch: true, isMobile: true });

async function setup(page: Page) {
  const unexpectedWrites: string[] = [];
  await mockMap(page);
  await page.route(`${AUTH_URL}/storage/v1/**`, route => {
    unexpectedWrites.push(route.request().url());
    return route.abort();
  });
  await page.route(`${AUTH_URL}/rest/v1/**`, route => {
    const request = route.request();
    const endpoint = new URL(request.url()).pathname.split('/').pop();
    if (endpoint === 'catalog_tree') return route.fulfill({ json: tree });
    if (endpoint === 'catalog_search') {
      const item = request.postDataJSON().p_query === 'napój' ? singleItem : groupItem;
      return route.fulfill({ json: { version: 1, total: 1, limit: 30, offset: 0, items: [item] } });
    }
    if (endpoint === 'catalog_group') return route.fulfill({ json: request.postDataJSON().p_group_id === singleItem.group_id
      ? { version: 1, group: { ...singleItem, path: single.product.path }, products: [{ ...single.product, offers: [lidlOffer] }] }
      : group });
    if (endpoint === 'catalog_product') return route.fulfill({ json: { ...single, offers: [lidlOffer] } });
    if (request.method() !== 'GET') unexpectedWrites.push(request.url());
    return route.fulfill({ json: [] });
  });
  return unexpectedWrites;
}

async function selectPhoto(page: Page) {
  const chooser = page.waitForEvent('filechooser');
  await page.getByRole('button', { name: 'Wybierz zdjęcie', exact: true }).click();
  await (await chooser).setFiles('tests/fixtures/leaflets/page-1.png');
}

test('paragon wymaga tylko zdjęcia i sieci oraz pozwala zasłonić dane', async ({ page }) => {
  const writes = await setup(page);
  await page.goto('/');
  await page.getByRole('link', { name: 'Dodaj paragon' }).click();
  const finish = page.getByRole('button', { name: 'Potwierdź paragon' });
  await expect(finish).toBeDisabled();
  await selectPhoto(page);
  await expect(finish).toBeDisabled();
  await page.getByRole('button', { name: 'Zasłoń fragment paragonu' }).click();
  await page.getByRole('button', { name: 'Zasłoń fragment zdjęcia paragonu' }).click({ position: { x: 45, y: 45 } });
  await expect(page.getByTestId('receipt-mask')).toBeVisible();
  await expect(page.getByTestId('receipt-mask')).toHaveCSS('left', /^(?:0|[0-9.]+)px$/);
  await page.getByRole('button', { name: 'Wybierz sieć sklepu' }).click();
  await expect(page.getByRole('heading', { name: 'Wybierz sieć sklepu' })).toBeVisible();
  for (const chain of ['Lidl', 'Biedronka', 'Dino', 'Kaufland', 'Carrefour']) {
    const option = page.getByRole('radio', { name: chain, exact: true });
    await expect(option).toBeVisible();
    const bounds = await option.boundingBox();
    expect(bounds?.height).toBeGreaterThanOrEqual(44);
    expect(bounds!.x + bounds!.width).toBeLessThanOrEqual(320);
  }
  await page.getByRole('radio', { name: 'Dino', exact: true }).tap();
  const selectedChain = page.getByRole('button', { name: 'Sieć sklepu: Dino' });
  await expect(selectedChain).toBeVisible();
  await selectedChain.tap();
  await expect(page.getByRole('radio', { name: 'Dino', exact: true })).toBeChecked();
  await page.getByRole('button', { name: 'Zamknij wybór sieci' }).tap();
  await expect(selectedChain).toBeVisible();
  await expect(page.getByRole('textbox', { name: /Szukaj produktu w katalogu|Cena z paragonu|Data z paragonu/ })).toHaveCount(0);
  await expect(page.getByRole('checkbox', { name: /Z kartą lojalnościową/ })).toHaveCount(0);
  await finish.click();
  await expect(page.getByRole('heading', { name: 'Zgłoszenie gotowe' })).toBeVisible();
  await expect(page.getByText('Zdjęcie i dane nie zostały wysłane.', { exact: false })).toBeVisible();
  await expect(page.getByRole('heading', { name: 'Dino', exact: true })).toBeVisible();
  await expect(page.getByText('Docelowo skrypt odczyta dane z paragonu', { exact: false })).toBeVisible();
  await expect(page.getByTestId('receipt-mask')).toHaveCount(1);
  expect(writes).toEqual([]);
});

test('korekta z karty produktu przenosi wariant i sieć, wymaga zdjęcia ceny', async ({ page }) => {
  const writes = await setup(page);
  await page.goto('/products?q=nap%C3%B3j');
  await page.getByRole('button', { name: `Pokaż produkty: ${singleItem.name}` }).click();
  await page.getByRole('button', { name: 'Zgłoś błędną cenę: Lidl', exact: true }).click();
  await expect(page.getByRole('heading', { name: 'Zgłoś błędną cenę' })).toBeVisible();
  await expect(page.getByRole('button', { name: 'Sieć sklepu: Lidl' })).toBeVisible();
  await expect(page.getByText(singleItem.name, { exact: true }).last()).toBeVisible();
  await expect(page.getByText('500 ml', { exact: true }).last()).toBeVisible();
  await page.getByRole('textbox', { name: 'Cena widziana na półce (zł)' }).fill('4.29');
  await page.getByRole('textbox', { name: 'Data obserwacji' }).fill('31.02.2026');
  const finish = page.getByRole('button', { name: 'Zakończ podgląd zgłoszenia' });
  await expect(finish).toBeDisabled();
  await selectPhoto(page);
  await finish.click();
  await expect(page.getByText('Wpisz poprawną datę', { exact: false })).toBeVisible();
  await page.getByRole('textbox', { name: 'Data obserwacji' }).fill('08.11.2026');
  await finish.click();
  await expect(page.getByRole('heading', { name: 'Zgłoszenie gotowe' })).toBeVisible();
  await expect(page.getByText(/Lidl · 4,29/)).toBeVisible();
  await expect(page.getByRole('img', { name: 'Zdjęcie ceny w podglądzie' })).toBeVisible();
  expect(writes).toEqual([]);
});
