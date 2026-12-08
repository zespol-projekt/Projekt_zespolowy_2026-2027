import { launchImageLibraryAsync } from 'expo-image-picker';

export async function pickProofPhoto() {
  const result = await launchImageLibraryAsync({ mediaTypes: ['images'], allowsMultipleSelection: false });
  if (result.canceled) return null;
  const photo = result.assets[0];
  if (!photo?.uri || (photo.type && photo.type !== 'image') ||
    (photo.mimeType && !photo.mimeType.startsWith('image/'))) {
    throw new Error('Wybierz plik ze zdjęciem.');
  }
  return photo;
}
