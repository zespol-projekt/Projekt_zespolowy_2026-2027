import { useRef, useState } from 'react';
import { Platform, Text, View } from 'react-native';
import * as Clipboard from 'expo-clipboard';
import { Button, Notice, useUI } from '@/components/ui/Controls';
import { saveShoppingFile } from './exportFile';
import { shoppingListFilename, shoppingListText } from './exportText';
import type { ShoppingItem } from './types';

export function ExportListPanel({ name, items, disabled }: { name: string; items: ShoppingItem[]; disabled: boolean }) {
  const ui = useUI();
  const [expanded, setExpanded] = useState(false);
  const [busy, setBusy] = useState(false);
  const working = useRef(false);
  const [message, setMessage] = useState('');
  const run = async (copy: boolean) => {
    if (working.current || disabled || !items.length) return;
    working.current = true; setBusy(true); setMessage('');
    try {
      const text = shoppingListText(items);
      if (copy) {
        const copied = await Clipboard.setStringAsync(text);
        if (!copied) throw new Error('Nie udało się skopiować listy. Spróbuj ponownie.');
        setMessage('Skopiowano listę do schowka.');
      } else setMessage(await saveShoppingFile(text, shoppingListFilename(name)));
    } catch (error) {
      setMessage(error instanceof Error ? error.message : 'Eksport nie powiódł się. Spróbuj ponownie.');
    } finally { working.current = false; setBusy(false); }
  };
  return <View style={ui.card}>
    <Button secondary title={expanded ? 'Zamknij eksport' : 'Eksportuj listę'} disabled={busy} onPress={() => setExpanded(value => !value)} />
    {expanded && <>
      <Text style={ui.muted}>Nazwa, potrzebna ilość i jednostka — jedna pozycja w wierszu. Obie opcje eksportują ten sam tekst.</Text>
      {!items.length && !disabled && <Text style={ui.text}>Dodaj produkty, aby wyeksportować listę.</Text>}
      <Button title="Kopiuj do schowka" disabled={disabled || !items.length || busy} onPress={() => void run(true)} />
      <Button secondary title="Zapisz jako .txt" disabled={disabled || !items.length || busy} onPress={() => void run(false)} />
      <Text style={ui.muted}>{Platform.OS === 'ios' ? 'W oknie systemowym wybierz „Zachowaj w Plikach” i folder docelowy.'
        : Platform.OS === 'android' ? 'Wybierz folder, np. własny folder w Dokumentach. Plik otworzysz w aplikacji Pliki.' : 'Plik zostanie przekazany do pobrania przez przeglądarkę.'}</Text>
      {busy && <Text style={ui.text} accessibilityLiveRegion="polite">Trwa eksport…</Text>}
    </>}
    {!!message && <Notice>{message}</Notice>}
  </View>;
}
