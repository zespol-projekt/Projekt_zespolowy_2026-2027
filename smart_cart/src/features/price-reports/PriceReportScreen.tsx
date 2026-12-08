import type { ImagePickerAsset } from 'expo-image-picker';
import { router, useIsFocused, useLocalSearchParams } from 'expo-router';
import { useState } from 'react';
import { ActivityIndicator, Pressable, Text, View } from 'react-native';
import { Button, Field, Notice, Screen, useUI } from '@/components/ui/Controls';
import { catalogV1Api } from '@/features/catalog/catalogV1Api';
import { useSessionKey, useSessionQuery } from '@/features/catalog/hooks';
import { money } from '@/features/catalog/types';
import { BRANDS, CHAINS, type Chain } from '@/features/stores/model';
import { ProofPhoto, type Mask } from './ProofPhoto';
import { ReportChainPicker } from './ReportChainPicker';
import { pickProofPhoto } from './photoPicker';
import { ReportProductPicker, reportProduct, type ReportProduct } from './ReportProductPicker';

const conditions = ['Z kartą lojalnościową', 'Po aktywacji kuponu', 'Przy zakupie kilku sztuk'] as const;
type Condition = typeof conditions[number];

function validDate(value: string) {
  const parts = /^(\d{2})\.(\d{2})\.(\d{4})$/.exec(value);
  if (!parts) return false;
  const [, day, month, year] = parts;
  const date = new Date(`${year}-${month}-${day}T00:00:00Z`);
  const today = new Intl.DateTimeFormat('sv-SE', { timeZone: 'Europe/Warsaw' }).format(new Date());
  return Number.isFinite(date.getTime()) && date.toISOString().slice(0, 10) === `${year}-${month}-${day}`
    && `${year}-${month}-${day}` <= today;
}

export default function PriceReportScreen() {
  const key = useSessionKey();
  const focused = useIsFocused();
  const params = useLocalSearchParams<{ mode?: string; productId?: string; chain?: string }>();
  const correction = params.mode === 'correction';
  const id = Number(params.productId);
  const productId = correction && Number.isSafeInteger(id) && id > 0 ? id : null;
  const chain = correction ? CHAINS.find(item => item === params.chain) : undefined;
  return key && focused ? <ReportEntry key={`${key}:${correction}:${productId}:${chain}`}
    correction={correction} productId={productId} chain={chain} /> : null;
}

function leaveReport(correction: boolean) {
  if (router.canGoBack()) router.back();
  else router.replace(correction ? '/products' : '/');
}

function ReportEntry({ correction, productId, chain }: { correction: boolean; productId: number | null; chain?: Chain }) {
  const lookup = useSessionQuery(signal => productId ? catalogV1Api.product(productId, signal) : Promise.resolve(null), [productId]);
  const title = correction ? 'Zgłoś błędną cenę' : 'Dodaj paragon';
  if (productId && (lookup.loading || lookup.error)) return <Screen title={title}>
    {lookup.loading && <ActivityIndicator accessibilityLabel="Pobieranie produktu z oferty" />}
    {lookup.error && <><Notice>{lookup.error}</Notice><Button secondary title="Ponów pobieranie produktu" onPress={lookup.reload} /></>}
    <Button secondary title="Wróć" onPress={() => leaveReport(correction)} />
  </Screen>;
  const product = lookup.data?.product;
  return <PriceReport correction={correction} initialChain={chain} title={title}
    initialProduct={product ? reportProduct(product.group.name, product) : null} />;
}

function PriceReport({ correction, initialChain, initialProduct, title }: {
  correction: boolean; initialChain?: Chain; initialProduct: ReportProduct | null; title: string;
}) {
  const ui = useUI();
  const [done, setDone] = useState(false);
  const [photo, setPhoto] = useState<ImagePickerAsset | null>(null);
  const [ready, setReady] = useState(false);
  const [photoError, setPhotoError] = useState('');
  const [picking, setPicking] = useState(false);
  const [masks, setMasks] = useState<Mask[]>([]);
  const [masking, setMasking] = useState(false);
  const [chain, setChain] = useState<Chain | null>(initialChain ?? null);
  const [product, setProduct] = useState(initialProduct);
  const [price, setPrice] = useState('');
  const [date, setDate] = useState('');
  const [selectedConditions, setSelectedConditions] = useState<Condition[]>([]);
  const [promotionDetails, setPromotionDetails] = useState('');
  const [error, setError] = useState('');
  const priceValue = Number(price.trim().replace(',', '.'));

  async function pickPhoto() {
    setPicking(true);
    setPhotoError('');
    try {
      const selected = await pickProofPhoto();
      if (!selected) return;
      setReady(previous => selected.uri === photo?.uri && previous);
      setPhoto(selected);
      setMasks([]);
      setMasking(false);
      setError('');
    } catch {
      setPhotoError('Nie udało się otworzyć zdjęcia. Spróbuj wybrać inne.');
    } finally { setPicking(false); }
  }

  function finish() {
    if (!photo || !ready || !chain) {
      setError('Dołącz zdjęcie i wybierz sieć sklepu.');
      return;
    }
    if (!correction) {
      setDone(true);
      return;
    }
    if (!product) {
      setError('Dołącz zdjęcie oraz wybierz sieć, produkt i wariant.');
      return;
    }
    if (!/^\d+(?:[,.]\d{1,2})?$/.test(price.trim()) || !Number.isFinite(priceValue) || priceValue <= 0) {
      setError('Wpisz poprawną cenę, np. 3,49.');
      return;
    }
    if (!validDate(date.trim())) {
      setError('Wpisz poprawną datę w formacie DD.MM.RRRR. Nie może być późniejsza niż dziś.');
      return;
    }
    if (selectedConditions.includes('Przy zakupie kilku sztuk') && !promotionDetails.trim()) {
      setError('Podaj wymaganą liczbę sztuk w szczegółach promocji.');
      return;
    }
    setError('');
    setDone(true);
  }

  if (done && photo && chain) return <Screen title="Zgłoszenie gotowe">
    <Notice>To lokalny podgląd zgłoszenia. Zdjęcie i dane nie zostały wysłane.</Notice>
    <View style={ui.card}>
      {correction && product ? <>
        <Text style={ui.heading}>{product.group}</Text>
        <Text style={ui.text}>{product.variant}</Text>
        <Text style={ui.text}>{BRANDS[chain].name} · {money(priceValue)}</Text>
        <Text style={ui.muted}>Data obserwacji · {date.trim()}</Text>
        <Text style={ui.text}>{selectedConditions.join(' · ') || 'Cena bez warunków'}</Text>
        {selectedConditions.length > 0 && !!promotionDetails.trim() && <Text style={ui.text}>{promotionDetails.trim()}</Text>}
      </> : <>
        <Text style={ui.muted}>Sieć sklepu</Text>
        <Text accessibilityRole="header" style={ui.heading}>{BRANDS[chain].name}</Text>
        <Text style={ui.text}>Docelowo skrypt odczyta dane z paragonu i przekaże zgłoszenie administratorowi.</Text>
      </>}
      <ProofPhoto photo={photo} masks={masks} label={correction ? 'Zdjęcie ceny w podglądzie' : 'Paragon w podglądzie zgłoszenia'} />
    </View>
    <Button title={correction ? 'Wróć do produktu' : 'Wróć na Start'} onPress={() => leaveReport(correction)} />
  </Screen>;

  const photoLabel = correction ? 'Zdjęcie ceny ze sklepu' : 'Zdjęcie paragonu';
  const photoFields = <View style={ui.card}>
    <Text accessibilityRole="header" style={ui.heading}>{photoLabel}</Text>
    <Text style={ui.muted}>{correction ? 'Pokaż na zdjęciu etykietę z nazwą produktu, ceną i warunkami promocji.' : 'Na paragonie zostaw widoczne datę, nazwę sklepu, produkt i cenę.'}</Text>
    <Button title={photo ? 'Zmień zdjęcie' : 'Wybierz zdjęcie'} secondary busy={picking} onPress={() => void pickPhoto()} />
    {photo && <ProofPhoto key={photo.uri} photo={photo} masks={masks} label={photoLabel}
      onLoad={() => setReady(true)} onError={() => {
        setReady(false);
        setPhotoError('Tego zdjęcia nie można wyświetlić. Wybierz inne.');
      }} onMask={masking ? mask => { setMasks(previous => [...previous, mask]); setMasking(false); } : undefined} />}
    {!correction && ready && <>
      <Button secondary title={masking ? 'Anuluj zaznaczanie' : 'Zasłoń fragment paragonu'} onPress={() => setMasking(!masking)} />
      {masking && <Notice>Dotknij miejsca na zdjęciu, w którym chcesz zakryć numer karty lub dane płatności.</Notice>}
      {masks.length > 0 && <Button secondary title="Cofnij ostatnią zasłonę" onPress={() => setMasks(previous => previous.slice(0, -1))} />}
    </>}
    {!!photoError && <Notice>{photoError}</Notice>}
  </View>;

  return <Screen title={title}>
    {!correction && photoFields}
    <ReportChainPicker value={chain} onSelect={setChain} />
    {correction && <>
      <ReportProductPicker value={product} onSelect={setProduct} />
      <View style={ui.card}>
        <Field label="Cena widziana na półce (zł)" placeholder="0,00" keyboardType="decimal-pad" maxLength={14} value={price} onChangeText={setPrice} />
        <Field label="Data obserwacji" placeholder="DD.MM.RRRR" maxLength={10} value={date} onChangeText={setDate} />
        <Text accessibilityRole="header" style={ui.heading}>Warunki ceny</Text>
        {conditions.map(condition => {
          const checked = selectedConditions.includes(condition);
          return <Pressable key={condition} accessibilityRole="checkbox" accessibilityState={{ checked }}
            onPress={() => setSelectedConditions(values => checked ? values.filter(value => value !== condition) : [...values, condition])}
            style={[ui.button, ui.secondary]}>
            <Text style={[ui.buttonText, ui.secondaryText]}>{checked ? '☑ ' : '☐ '}{condition}</Text>
          </Pressable>;
        })}
        {selectedConditions.length > 0 && <Field label="Szczegóły promocji" placeholder="Np. minimum 2 sztuki" maxLength={120} value={promotionDetails} onChangeText={setPromotionDetails} />}
        {selectedConditions.length === 0 && <Text style={ui.muted}>Cena bez dodatkowych warunków</Text>}
      </View>
      {photoFields}
    </>}
    {!!error && <Notice>{error}</Notice>}
    <Button title={correction ? 'Zakończ podgląd zgłoszenia' : 'Potwierdź paragon'}
      disabled={!ready || picking || masking || (!correction && !chain)} onPress={finish} />
    <Button secondary title="Anuluj zgłoszenie" onPress={() => leaveReport(correction)} />
  </Screen>;
}
