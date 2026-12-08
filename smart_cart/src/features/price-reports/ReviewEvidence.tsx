import { useState } from 'react';
import { Image, Modal, StyleSheet, useWindowDimensions, View } from 'react-native';
import { Button, useUI } from '@/components/ui/Controls';
import { useTheme } from '@/features/theme/ThemeProvider';
import type { DemoReport } from './reviewDemo';

const receipt = require('@/assets/images/review/receipt.jpg');
const shelf = require('@/assets/images/review/shelf.jpg');

export function ReviewEvidence({ report }: { report: DemoReport }) {
  const [zoom, setZoom] = useState(false);
  const [original, setOriginal] = useState(false);
  const { colors } = useTheme();
  const { height } = useWindowDimensions();
  const ui = useUI();
  const attachment = original ? undefined : report.attachment;
  const source = attachment ? { uri: attachment.uri } : report.kind === 'receipt' ? receipt : shelf;
  const label = attachment ? 'Zdjęcie dodane przez zgłaszającego' : report.kind === 'receipt' ? 'Przykładowy paragon z zasłoniętymi danymi' : 'Przykładowe zdjęcie etykiety cenowej';
  return <View style={{ gap: 8 }}>
    <Image source={source} accessibilityLabel={label} resizeMode="contain" style={[styles.preview, { backgroundColor: colors.input }]} />
    {report.attachment && <Button title={original ? 'Pokaż uzupełnienie' : 'Pokaż pierwszy dowód'} secondary onPress={() => setOriginal(!original)} />}
    <Button title="Powiększ dowód" secondary onPress={() => setZoom(true)} />
    <Modal visible={zoom} transparent animationType="fade" onRequestClose={() => setZoom(false)}>
      <View style={[styles.overlay, { backgroundColor: colors.overlay }]}>
        <View accessibilityViewIsModal style={[ui.card, styles.dialog]}>
          <Image source={source} accessibilityLabel={label} resizeMode="contain" style={{ width: '100%', height: height * .71 }} />
          <Button title="Zamknij podgląd zdjęcia" secondary onPress={() => setZoom(false)} />
        </View>
      </View>
    </Modal>
  </View>;
}

const styles = StyleSheet.create({
  preview: { width: '100%', height: 245, borderRadius: 12 },
  overlay: { flex: 1, alignItems: 'center', justifyContent: 'center', padding: 14 },
  dialog: { width: '100%', maxWidth: 850 },
});
