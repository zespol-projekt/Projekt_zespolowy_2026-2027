import test from 'node:test';
import assert from 'node:assert/strict';
import { Buffer } from 'node:buffer';
import { shoppingListFilename, shoppingListText } from '../src/features/catalog/exportText.ts';

const item = (changes = {}) => ({
  id: 'item', list_id: 'list', group_id: 1, group: { id: 1, name: 'Jabłka', unit: 'g' },
  quantity: 500.25, unit: 'g', selected_product_id: null, selected_product: null, extra_store_ids: [], ...changes,
});

test('export keeps needed quantities, units, Polish names and selected variants', () => {
  const text = shoppingListText([
    item(), item({ quantity: 1500, unit: 'ml', selected_product: { id: 3, canonical_name: 'Mleko Łąkowe 3,2%' } }),
    item({ quantity: 10, unit: 'szt', group: { id: 2, name: 'Jajka', unit: 'szt' } }),
  ]);
  assert.equal(text, 'Jabłka — 500,25 g\nMleko Łąkowe 3,2% — 1500 ml\nJajka — 10 szt');
  assert.equal(Buffer.from(text, 'utf8').toString('utf8'), text);
});

test('every item occupies exactly one line even with whitespace in its name', () => {
  assert.equal(shoppingListText([item({ selected_product: { id: 2, canonical_name: '  Żółty\r\nser\t Gouda ' } })]), 'Żółty ser Gouda — 500,25 g');
  assert.equal(shoppingListText([]), '');
});

test('filename cannot escape its folder and always has a txt extension', () => {
  const filename = shoppingListFilename('../Zakupy: weekend/święta?', new Date(12345));
  assert.equal(filename, '..-Zakupy- weekend-święta--12345.txt');
  assert.equal(shoppingListFilename('  ', new Date(12345)), 'lista-zakupow-12345.txt');
  assert.ok(shoppingListFilename('a'.repeat(200), new Date(12345)).length < 90);
});
