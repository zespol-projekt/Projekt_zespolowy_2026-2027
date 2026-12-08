import { expect, test } from '@playwright/test';
import { AUTH_URL, mockMap } from './map-fixture';

test.use({ viewport: { width: 1280, height: 900 } });

test('osobna strona porównuje dowód z katalogiem i oddziela zatwierdzenie od publikacji', async ({ page, context }, testInfo) => {
  await mockMap(page);
  await page.goto('/price-review');
  await expect(page).toHaveURL(/\/price-review$/);
  await expect(page.getByRole('heading', { name: 'Kolejka zgłoszeń' })).toBeVisible();
  await expect(page.getByRole('tab', { name: 'Start', exact: true })).toHaveCount(0);
  await expect(page.getByRole('button', { name: 'Otwórz menu', exact: true })).toHaveCount(0);
  const proof = await page.getByRole('img', { name: 'Przykładowy paragon z zasłoniętymi danymi' }).boundingBox();
  const prices = await page.getByRole('heading', { name: 'Porównanie cen' }).boundingBox();
  expect(prices!.x).toBeGreaterThan(proof!.x + proof!.width);
  await expect(page.getByText('3,99 zł', { exact: true })).toBeVisible();
  await page.screenshot({ path: testInfo.outputPath('panel-desktop.png') });
  await page.getByRole('button', { name: 'Zatwierdź', exact: true }).click();
  await expect(page.getByRole('button', { name: 'Opublikuj', exact: true })).toBeEnabled();
  await expect(page.getByText('3,99 zł', { exact: true })).toBeVisible();
  const shopper = await context.newPage();
  await shopper.setViewportSize({ width: 390, height: 678 });
  await mockMap(shopper);
  await shopper.goto('/profile');
  await expect(shopper.getByRole('heading', { name: 'Mój profil' })).toBeVisible();
  await expect(shopper.getByRole('button', { name: /Panel weryfikacji/ })).toHaveCount(0);
  await shopper.getByRole('button', { name: 'Moje zgłoszenia', exact: true }).click();
  await expect(shopper.getByRole('heading', { name: 'Moje zgłoszenia' })).toBeVisible();
  await expect(shopper.getByRole('button', { name: /panelu weryfikacji/i })).toHaveCount(0);
  await expect(shopper.getByText('Zatwierdzone · czeka na publikację', { exact: true })).toBeVisible();
  await page.getByRole('button', { name: 'Opublikuj', exact: true }).click();
  await expect(page.getByText('Cena jest widoczna w katalogu demonstracyjnym.')).toBeVisible();
  await expect(page.getByText('3,99 zł', { exact: true })).toHaveCount(0);
  await expect(shopper.getByText('Cena została opublikowana w katalogu demonstracyjnym.')).toBeVisible();
  await shopper.screenshot({ path: testInfo.outputPath('moje-zgloszenia-mobile.png') });
});

test('prośba o uzupełnienie wraca z nowym dowodem, a odrzucenie pokazuje powód', async ({ page, context }) => {
  await mockMap(page);
  const writes: string[] = [];
  context.on('request', request => {
    if (request.url().startsWith(`${AUTH_URL}/storage/`) ||
      (request.url().startsWith(`${AUTH_URL}/rest/`) && request.method() !== 'GET')) writes.push(request.url());
  });
  await page.goto('/price-review');
  await page.getByRole('button', { name: 'Otwórz zgłoszenie SC-1042' }).click();
  await page.getByRole('button', { name: 'Poproś o uzupełnienie' }).click();
  const request = page.getByRole('button', { name: 'Zapisz prośbę o uzupełnienie' });
  await expect(request).toBeDisabled();
  await page.getByRole('textbox', { name: 'Czego brakuje w zgłoszeniu?' }).fill('Dodaj zdjęcie całej etykiety.');
  await request.click();
  const shopper = await context.newPage();
  await mockMap(shopper);
  await shopper.goto('/my-price-reports');
  await expect(shopper.getByText('Prośba weryfikatora', { exact: true })).toBeVisible();
  await expect(shopper.getByText('Dodaj zdjęcie całej etykiety.', { exact: true })).toBeVisible();
  const supplement = shopper.getByRole('button', { name: 'Przekaż do ponownej weryfikacji' });
  await expect(supplement).toBeDisabled();
  const chooser = shopper.waitForEvent('filechooser');
  await shopper.getByRole('button', { name: 'Dodaj dodatkowe zdjęcie' }).click();
  await (await chooser).setFiles('tests/fixtures/leaflets/page-1.png');
  await supplement.click();
  await expect(shopper.getByText('Dodano uzupełnienie.', { exact: false })).toBeVisible();
  await expect(page.getByRole('img', { name: 'Zdjęcie dodane przez zgłaszającego' })).toBeVisible();
  await page.getByRole('button', { name: 'Pokaż pierwszy dowód' }).click();
  await expect(page.getByRole('img', { name: 'Przykładowe zdjęcie etykiety cenowej' })).toBeVisible();
  await page.getByRole('button', { name: 'Odrzuć', exact: true }).click();
  await page.getByRole('textbox', { name: 'Powód odrzucenia' }).fill('Etykieta pokazuje inny wariant produktu.');
  await page.getByRole('button', { name: 'Potwierdź odrzucenie' }).click();
  await expect(shopper.getByText('Etykieta pokazuje inny wariant produktu.', { exact: true })).toBeVisible();
  expect(writes).toEqual([]);
});
