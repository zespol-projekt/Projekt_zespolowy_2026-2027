import type { ShoppingItem } from './types';

/** A name can never introduce another line into the exported shopping list. */
const oneLine = (value: string) => value.replace(/\s+/gu, ' ').trim();

export function shoppingListText(items: readonly ShoppingItem[]): string {
  return items.map(item => {
    const name = oneLine(item.selected_product?.canonical_name ?? item.group.name);
    const quantity = String(item.quantity).replace('.', ',');
    return `${name} — ${quantity} ${item.unit}`;
  }).join('\n');
}

export function shoppingListFilename(name: string, date = new Date()): string {
  const safe = oneLine(name).replace(/[<>:"/\\|?*\u0000-\u001f]/gu, '-').replace(/[. ]+$/u, '').slice(0, 60) || 'lista-zakupow';
  return `${safe}-${date.getTime()}.txt`;
}
