import { useIsFocused } from 'expo-router';
import { SymbolView } from 'expo-symbols';
import { useState } from 'react';
import { Pressable, ScrollView, StyleSheet, Text, useWindowDimensions, View } from 'react-native';
import { Button, Field, Notice, useUI } from '@/components/ui/Controls';
import { useSessionKey } from '@/features/catalog/hooks';
import { money } from '@/features/catalog/types';
import { useTheme } from '@/features/theme/ThemeProvider';
import { ReviewEvidence } from './ReviewEvidence';
import { useReviewDemo } from './ReviewDemoProvider';
import { ReviewStatus } from './ReviewStatus';
import { demoOffer, reportKind, reviewDate, type DemoReport, type ReviewStatus as Status } from './reviewDemo';

const filters: { title: string; statuses?: Status[] }[] = [
  { title: 'Wszystkie' },
  { title: 'Do weryfikacji', statuses: ['pending'] },
  { title: 'Do uzupełnienia', statuses: ['supplement'] },
  { title: 'Do publikacji', statuses: ['approved'] },
  { title: 'Zamknięte', statuses: ['rejected', 'published'] },
];

export default function ReviewQueueScreen() {
  const session = useSessionKey();
  const focused = useIsFocused();
  if (!session || !focused) return null;
  return <ReviewQueue />;
}

function ReviewQueue() {
  const { width } = useWindowDimensions();
  const { colors } = useTheme();
  const ui = useUI();
  const { state } = useReviewDemo();
  const [filter, setFilter] = useState(0);
  const [selected, setSelected] = useState<string | null>(null);
  const wide = width >= 980;
  const list = state.reports.filter(report => !filters[filter].statuses || filters[filter].statuses?.includes(report.status));
  const active = list.find(report => report.id === selected) ?? list[0];
  return <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={[ui.screen, styles.workspace]}>
    <View style={styles.toolbar}>
      <View style={{ flex: 1, minWidth: 240, gap: 4 }}>
        <Text accessibilityRole="header" style={ui.title}>Weryfikacja zgłoszeń cen</Text>
        <Text style={ui.muted}>Tryb demonstracyjny · przykładowa kolejka</Text>
      </View>
    </View>
    <View style={[styles.layout, wide && styles.wide]}>
      <View style={[ui.card, wide && styles.queue]}>
        <Text accessibilityRole="header" style={ui.heading}>Kolejka zgłoszeń</Text>
        <View style={ui.row}>
          {filters.map(({ title, statuses }, index) => {
            const count = state.reports.filter(report => !statuses || statuses.includes(report.status)).length;
            return <Pressable key={title} accessibilityRole="button" aria-pressed={filter === index}
              onPress={() => setFilter(index)} style={[styles.filter, { backgroundColor: filter === index ? colors.secondary : colors.surface, borderColor: colors.border }]}>
              <Text style={[ui.muted, filter === index && { color: colors.link, fontWeight: '700' }]}>{title} · {count}</Text>
            </Pressable>;
          })}
        </View>
        {list.map(report => {
          const current = active?.id === report.id;
          return <Pressable key={report.id} accessibilityRole="button" accessibilityLabel={`Otwórz zgłoszenie ${report.id}`}
            aria-pressed={current} onPress={() => setSelected(report.id)}
            style={[styles.queueItem, { backgroundColor: current ? colors.secondary : colors.surface, borderColor: current ? colors.link : colors.border }]}>
            <Text style={ui.muted}>{report.id} · {reportKind(report.kind)} · {reviewDate(report.observedAt)}</Text>
            <Text style={ui.heading}>{demoOffer.product}</Text>
            <Text style={ui.text}>{demoOffer.chain} · {money(report.price)}</Text>
            <ReviewStatus status={report.status} />
          </Pressable>;
        })}
        {list.length === 0 && <Text style={ui.muted}>Brak zgłoszeń w tej kolejce.</Text>}
      </View>
      {active ? <ReviewDetails key={active.id} report={active} columns={width >= 760} />
        : <View style={[ui.card, styles.details]}><Text style={ui.text}>Wybierz inną kolejkę, aby otworzyć zgłoszenie.</Text></View>}
    </View>
  </ScrollView>;
}

function ReviewDetails({ report, columns }: { report: DemoReport; columns: boolean }) {
  const { colors } = useTheme();
  const ui = useUI();
  const { state, dispatch } = useReviewDemo();
  const [decision, setDecision] = useState<'reject' | 'request' | null>(null);
  const [note, setNote] = useState('');
  const stale = report.observedAt < state.catalog.observedAt;
  const difference = Math.round((report.price - state.catalog.price) * 100) / 100;
  const request = decision === 'request';
  const selectDecision = (next: typeof decision) => { setDecision(next); setNote(''); };

  return <View style={styles.details}>
    <View style={ui.card}>
      <View style={styles.toolbar}>
        <View style={{ flex: 1, gap: 4 }}>
          <Text style={ui.muted}>{report.id} · {reportKind(report.kind)}</Text>
          <Text accessibilityRole="header" style={ui.heading}>{demoOffer.product}</Text>
          <Text style={ui.text}>{demoOffer.variant} · {demoOffer.chain}</Text>
        </View>
        <ReviewStatus status={report.status} />
      </View>
      <View style={{ flexDirection: columns ? 'row' : 'column', gap: 12, alignItems: 'stretch' }}>
        <View style={[styles.comparison, { borderColor: colors.border, backgroundColor: colors.background }]}>
          <Text accessibilityRole="header" style={ui.heading}>Dowód</Text>
          <ReviewEvidence key={report.attachment?.uri ?? report.kind} report={report} />
          <Text style={ui.muted}>{report.kind === 'receipt' ? 'Data na paragonie' : 'Data obserwacji'} · {reviewDate(report.observedAt)}</Text>
        </View>
        <View style={[styles.comparison, { borderColor: colors.border, backgroundColor: colors.background }]}>
          <Text accessibilityRole="header" style={ui.heading}>Porównanie cen</Text>
          <Text style={ui.muted}>{report.kind === 'receipt' ? 'Cena odczytana z paragonu' : 'Cena zgłoszona'}</Text>
          <Text style={[styles.price, { color: colors.link }]}>{money(report.price)}</Text>
          <Text style={ui.muted}>Cena w katalogu (demo)</Text>
          <Text style={[styles.price, { color: colors.text }]}>{money(state.catalog.price)}</Text>
          <Text style={ui.muted}>Obserwacja katalogowa · {reviewDate(state.catalog.observedAt)}</Text>
          <View style={[styles.condition, { backgroundColor: colors.secondary }]}>
            <SymbolView name={{ ios: 'creditcard', android: 'credit_card', web: 'credit_card' }} size={18} tintColor={colors.link} />
            <Text style={{ color: colors.link, flex: 1 }}>{demoOffer.condition}</Text>
          </View>
          <Text style={ui.text}>{difference === 0 ? 'Zgodna z ceną w katalogu' : `Różnica względem katalogu · ${difference > 0 ? '+' : '−'}${money(Math.abs(difference))}`}</Text>
        </View>
      </View>
    </View>

    <View style={ui.card}>
      <Text accessibilityRole="header" style={ui.heading}>Decyzja i publikacja</Text>
      {report.status === 'pending' && <>
        <Text style={ui.text}>Przed zatwierdzeniem sprawdź, czy dowód potwierdza sieć, wariant, datę, cenę i warunki promocji.</Text>
        <View style={ui.row}>
          <Button title="Zatwierdź" onPress={() => { selectDecision(null); dispatch({ id: report.id, type: 'approve' }); }} />
          <Button title="Poproś o uzupełnienie" secondary onPress={() => selectDecision('request')} />
          <Button title="Odrzuć" secondary onPress={() => selectDecision('reject')} />
        </View>
        {decision && <>
          <Field label={request ? 'Czego brakuje w zgłoszeniu?' : 'Powód odrzucenia'} multiline maxLength={240} value={note} onChangeText={setNote} />
          <View style={ui.row}>
            <Button title={request ? 'Zapisz prośbę o uzupełnienie' : 'Potwierdź odrzucenie'} disabled={!note.trim()}
              onPress={() => { dispatch({ id: report.id, type: decision, note }); selectDecision(null); }} />
            <Button title="Anuluj decyzję" secondary onPress={() => selectDecision(null)} />
          </View>
        </>}
      </>}
      {report.status === 'approved' && <>
        <Text style={ui.text}>Zatwierdzona cena czeka. Publikacja uaktualni wycenę dla tej sieci, wariantu i warunków promocji.</Text>
        {stale && <Notice>W katalogu jest nowsza obserwacja. Publikacja tego zgłoszenia jest zablokowana.</Notice>}
        <View style={ui.row}><Button title="Opublikuj" disabled={stale} onPress={() => dispatch({ id: report.id, type: 'publish' })} /></View>
      </>}
      {report.status === 'supplement' && <Notice>Czeka na odpowiedź zgłaszającego. {report.note}</Notice>}
      {report.status === 'rejected' && <Notice>Powód widoczny dla zgłaszającego: {report.note}</Notice>}
      {report.status === 'published' && <Text style={ui.text} accessibilityLiveRegion="polite">Cena jest widoczna w katalogu demonstracyjnym.</Text>}
      <Text style={ui.muted}>Dopiero akcja „Opublikuj” zmienia cenę w podglądzie katalogu.</Text>
    </View>
  </View>;
}

const styles = StyleSheet.create({
  workspace: { paddingTop: 16 },
  toolbar: { flexDirection: 'row', flexWrap: 'wrap', gap: 12, alignItems: 'flex-start', justifyContent: 'space-between' },
  layout: { gap: 18 },
  wide: { flexDirection: 'row', alignItems: 'flex-start' },
  queue: { width: 290 },
  details: { flex: 1, minWidth: 0, gap: 12 },
  filter: { minHeight: 34, justifyContent: 'center', borderRadius: 8, paddingHorizontal: 8, borderWidth: 1 },
  queueItem: { borderWidth: 1, borderRadius: 12, padding: 10, gap: 5 },
  comparison: { flex: 1, minWidth: 0, gap: 9, padding: 12, borderWidth: 1, borderRadius: 14 },
  price: { fontSize: 26, fontWeight: '800', fontVariant: ['tabular-nums'] },
  condition: { flexDirection: 'row', alignItems: 'center', gap: 8, padding: 8, borderRadius: 8, alignSelf: 'flex-start' },
});
