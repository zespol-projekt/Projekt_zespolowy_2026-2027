import { SymbolView } from 'expo-symbols';
import { useRef, useState, type ComponentRef } from 'react';
import { Image, Keyboard, Modal, Platform, Pressable, ScrollView, StyleSheet, Text, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView } from 'react-native-safe-area-context';
import { useUI } from '@/components/ui/Controls';
import { CHAIN_LOGOS } from '@/features/stores/chainLogos';
import { BRANDS, CHAINS, type Chain } from '@/features/stores/model';
import { useTheme } from '@/features/theme/ThemeProvider';

function ChainLogo({ chain }: { chain: Chain }) {
  const { colors } = useTheme();
  return <View style={[styles.logoTile, { borderColor: colors.border }]}>
    <Image source={{ uri: CHAIN_LOGOS[chain] }} style={styles.logo} resizeMode="contain" accessible={false} />
  </View>;
}

export function ReportChainPicker({ value, onSelect }: { value: Chain | null; onSelect: (chain: Chain) => void }) {
  const { colors } = useTheme();
  const ui = useUI();
  const [open, setOpen] = useState(false);
  const trigger = useRef<ComponentRef<typeof View>>(null);
  const panel = useRef<ComponentRef<typeof SafeAreaView>>(null);

  function close() {
    setOpen(false);
    if (Platform.OS === 'web') requestAnimationFrame(() => trigger.current?.focus());
  }

  return <View style={ui.card}>
    <Text style={ui.label}>Sieć sklepu</Text>
    <Pressable ref={trigger} accessibilityRole="button" aria-expanded={open} accessibilityState={{ expanded: open }}
      accessibilityLabel={value ? `Sieć sklepu: ${BRANDS[value].name}` : 'Wybierz sieć sklepu'}
      onPress={() => { Keyboard.dismiss(); setOpen(true); }}
      style={({ pressed }) => [styles.trigger, { backgroundColor: pressed ? colors.secondary : colors.surface, borderColor: colors.border }]}>
      {value ? <ChainLogo chain={value} /> : <SymbolView name={{ ios: 'storefront', android: 'storefront', web: 'storefront' }}
        tintColor={colors.link} size={24} />}
      <Text style={[ui.text, styles.triggerText, !value && { color: colors.muted }]}>{value ? BRANDS[value].name : 'Wybierz sieć sklepu'}</Text>
      <SymbolView name={{ ios: 'chevron.down', android: 'expand_more', web: 'expand_more' }} tintColor={colors.muted} size={20} />
    </Pressable>

    <Modal transparent visible={open} animationType={Platform.OS === 'web' ? 'none' : 'slide'} onRequestClose={close}
      onShow={() => { if (Platform.OS === 'web') panel.current?.focus(); }}>
      <SafeAreaProvider style={styles.overlay}>
        <Pressable accessible={false} tabIndex={-1} importantForAccessibility="no" onPress={close}
          style={[StyleSheet.absoluteFill, { backgroundColor: colors.overlay }]} />
        <SafeAreaView ref={panel} tabIndex={-1} accessibilityViewIsModal edges={['bottom', 'left', 'right']}
          style={[styles.panel, { backgroundColor: colors.surface, borderColor: colors.border }]}>
          <View style={[styles.handle, { backgroundColor: colors.border }]} />
          <View style={styles.header}>
            <Text accessibilityRole="header" style={[ui.heading, styles.triggerText]}>Wybierz sieć sklepu</Text>
            <Pressable accessibilityRole="button" accessibilityLabel="Zamknij wybór sieci"
              onPress={close} style={({ pressed }) => [styles.close, pressed && { backgroundColor: colors.secondary }]}>
              <SymbolView name={{ ios: 'xmark', android: 'close', web: 'close' }} tintColor={colors.text} size={20} />
            </Pressable>
          </View>
          <ScrollView style={styles.list} contentContainerStyle={styles.listContent} keyboardShouldPersistTaps="handled">
            {CHAINS.map(chain => {
              const checked = chain === value;
              return <Pressable key={chain} accessibilityRole="radio" accessibilityLabel={BRANDS[chain].name}
                aria-checked={checked} accessibilityState={{ checked }} onPress={() => { onSelect(chain); close(); }}
                style={({ pressed }) => [styles.option, {
                  backgroundColor: checked || pressed ? colors.secondary : colors.surface,
                  borderColor: checked ? colors.link : colors.border,
                }]}>
                <ChainLogo chain={chain} />
                <Text style={[ui.text, styles.optionText]}>{BRANDS[chain].name}</Text>
                <View aria-hidden style={[styles.radio, { borderColor: checked ? colors.link : colors.muted }]}>
                  {checked && <View style={[styles.radioDot, { backgroundColor: colors.link }]} />}
                </View>
              </Pressable>;
            })}
          </ScrollView>
        </SafeAreaView>
      </SafeAreaProvider>
    </Modal>
  </View>;
}

const styles = StyleSheet.create({
  trigger: { minHeight: 56, flexDirection: 'row', alignItems: 'center', gap: 12, borderWidth: 1, borderRadius: 12, padding: 8, paddingHorizontal: 12 },
  triggerText: { flex: 1, minWidth: 0 },
  overlay: { flex: 1, alignItems: 'center', justifyContent: 'flex-end' },
  panel: { width: '100%', maxWidth: 520, maxHeight: '88%', borderTopWidth: 1, borderTopLeftRadius: 24, borderTopRightRadius: 24, overflow: 'hidden' },
  handle: { width: 36, height: 4, alignSelf: 'center', borderRadius: 2, marginTop: 8 },
  header: { flexDirection: 'row', alignItems: 'center', gap: 8, paddingHorizontal: 16, paddingTop: 4 },
  close: { width: 44, height: 44, alignItems: 'center', justifyContent: 'center', borderRadius: 12 },
  list: { flexShrink: 1 },
  listContent: { paddingHorizontal: 16, paddingTop: 2, paddingBottom: 16, gap: 8 },
  option: { minHeight: 58, flexDirection: 'row', alignItems: 'center', gap: 12, padding: 8, paddingHorizontal: 12, borderWidth: 1, borderRadius: 14 },
  optionText: { flex: 1, minWidth: 0, fontSize: 16, fontWeight: '700' },
  logoTile: { width: 44, height: 36, padding: 4, backgroundColor: '#FFFFFF', borderWidth: 1, borderRadius: 8 },
  logo: { width: '100%', height: '100%' },
  radio: { width: 20, height: 20, borderWidth: 1.5, borderRadius: 10, alignItems: 'center', justifyContent: 'center' },
  radioDot: { width: 9, height: 9, borderRadius: 5 },
});
