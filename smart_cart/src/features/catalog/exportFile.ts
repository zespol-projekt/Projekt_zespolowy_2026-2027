import { Platform } from 'react-native';
import { File, Paths } from 'expo-file-system';
import { StorageAccessFramework, EncodingType, readAsStringAsync, writeAsStringAsync } from 'expo-file-system/legacy';
import * as Sharing from 'expo-sharing';

export async function saveShoppingFile(text: string, filename: string): Promise<string> {
  if (Platform.OS === 'android') {
    const permission = await StorageAccessFramework.requestDirectoryPermissionsAsync();
    if (!permission.granted) return 'Anulowano wybór folderu. Plik nie został zapisany.';
    const uri = await StorageAccessFramework.createFileAsync(permission.directoryUri, filename.slice(0, -4), 'text/plain');
    await writeAsStringAsync(uri, text, { encoding: EncodingType.UTF8 });
    if (await readAsStringAsync(uri, { encoding: EncodingType.UTF8 }) !== text) throw new Error('Nie udało się potwierdzić zawartości pliku.');
    return `Zapisano ${filename}. Znajdziesz go w wybranym folderze w aplikacji Pliki.`;
  }

  if (!await Sharing.isAvailableAsync()) throw new Error('Zapisywanie plików jest niedostępne na tym urządzeniu. Możesz skopiować listę.');
  const file = new File(Paths.cache, filename);
  try {
    file.create();
    await file.write(text, { encoding: 'utf8' });
    if (await file.text() !== text) throw new Error('Nie udało się potwierdzić zawartości pliku.');
    await Sharing.shareAsync(file.uri, { mimeType: 'text/plain', UTI: 'public.plain-text', dialogTitle: 'Zapisz listę zakupów' });
    // The share sheet does not report whether the user saved or cancelled.
    return 'Zamknięto okno zapisu. Jeśli wybrano „Zachowaj w Plikach”, lista jest w wybranym tam folderze.';
  } finally {
    if (file.exists) file.delete();
  }
}
