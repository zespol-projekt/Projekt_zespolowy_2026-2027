import type { ImagePickerAsset } from 'expo-image-picker';
import { router, useIsFocused } from 'expo-router';
import { useState } from 'react';
import { Text, View } from 'react-native';
import { Button, Notice, Screen, useUI } from '@/components/ui/Controls';
import { useSessionKey } from '@/features/catalog/hooks';
import { money } from '@/features/catalog/types';
import { ProofPhoto } from './ProofPhoto';
import { useReviewDemo } from './ReviewDemoProvider';
import { ReviewStatus } from './ReviewStatus';
import { pickProofPhoto } from './photoPicker';
import { demoOffer, reportKind, reviewDate, type DemoReport } from './reviewDemo';

export default function MyPriceReportsScreen() {
  const session = useSessionKey();
  const focused = useIsFocused();
  return session && focused ? <MyReports /> : null;
}

function MyReports() {
  const { state } = useReviewDemo();
  return <Screen title="Moje zgłoszenia">
    <Notice>Tryb demonstracyjny. Poniżej są przykładowe zgłoszenia.</Notice>
    {state.reports.map(report => <ReportCard key={report.id} report={report} />)}
    <Button secondary title="Wróć do profilu" onPress={() => router.navigate('/profile')} />
  </Screen>;
}

function ReportCard({ report }: { report: DemoReport }) {
  const ui = useUI();
  return <View style={ui.card}>
    <Text style={ui.muted}>{report.id} · {reportKind(report.kind)} · {reviewDate(report.observedAt)}</Text>
    <Text accessibilityRole="header" style={ui.heading}>{demoOffer.product}</Text>
    <Text style={ui.text}>{demoOffer.variant} · {demoOffer.chain} · {money(report.price)}</Text>
    <Text style={ui.muted}>{demoOffer.condition}</Text>
    <ReviewStatus status={report.status} />
    {report.status === 'approved' && <Text style={ui.text}>Cena pojawi się w katalogu po publikacji.</Text>}
    {report.status === 'published' && <Text style={ui.text}>Cena została opublikowana w katalogu demonstracyjnym.</Text>}
    {report.status === 'rejected' && report.note && <Notice>{report.note}</Notice>}
    {report.status === 'supplement' && <Supplement report={report} />}
    {report.status === 'pending' && report.attachment && <Text style={ui.text}>Dodano uzupełnienie. Zgłoszenie wróciło do weryfikacji.</Text>}
  </View>;
}

function Supplement({ report }: { report: DemoReport }) {
  const ui = useUI();
  const { dispatch } = useReviewDemo();
  const [photo, setPhoto] = useState<ImagePickerAsset | null>(null);
  const [ready, setReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const [error, setError] = useState('');
  async function pick() {
    setBusy(true);
    setError('');
    try {
      const selected = await pickProofPhoto();
      if (selected) {
        setReady(previous => selected.uri === photo?.uri && previous);
        setPhoto(selected);
      }
    } catch { setError('Nie udało się otworzyć zdjęcia. Wybierz inny plik.'); }
    finally { setBusy(false); }
  }
  return <View style={{ gap: 8 }}>
    <Text style={ui.text}>Prośba weryfikatora</Text>
    {report.note && <Notice>{report.note}</Notice>}
    <Button secondary title={photo ? 'Zmień dodatkowe zdjęcie' : 'Dodaj dodatkowe zdjęcie'} busy={busy} onPress={() => void pick()} />
    {photo && <ProofPhoto key={photo.uri} photo={photo} masks={[]} label="Podgląd dodatkowego zdjęcia"
      onLoad={() => setReady(true)} onError={() => { setReady(false); setError('Nie można wyświetlić zdjęcia. Wybierz inne.'); }} />}
    {!!error && <Notice>{error}</Notice>}
    <Button title="Przekaż do ponownej weryfikacji" disabled={!ready || !photo || busy} onPress={() => {
      if (ready && photo) dispatch({ type: 'supplement', id: report.id, attachment: photo });
    }} />
  </View>;
}
