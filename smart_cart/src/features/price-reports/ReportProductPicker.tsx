import { useState } from 'react';
import { ActivityIndicator, Text, View } from 'react-native';
import { Button, Field, Notice, useUI } from '@/components/ui/Controls';
import type { CatalogProduct } from '@/features/catalog/catalogV1';
import { catalogV1Api } from '@/features/catalog/catalogV1Api';
import { useDebounced, useSessionQuery } from '@/features/catalog/hooks';
import { amount } from '@/features/catalog/types';

export type ReportProduct = { id: number; group: string; variant: string };

export function reportProduct(group: string, product: Omit<CatalogProduct, 'offers'>): ReportProduct {
  const { label, quantity, unit } = product.package;
  const size = label ?? (quantity !== null && unit ? amount(quantity, unit) : '');
  const variant = product.name === group && size ? size : [product.name, size].filter(Boolean).join(' · ');
  return { id: product.product_id, group, variant };
}

export function ReportProductPicker({ value, onSelect }: {
  value: ReportProduct | null; onSelect: (product: ReportProduct | null) => void;
}) {
  const ui = useUI();
  const [query, setQuery] = useState('');
  const [groupId, setGroupId] = useState<number | null>(null);
  const term = useDebounced(query.trim());
  const search = useSessionQuery(signal => term.length >= 2 && !value && groupId === null
    ? catalogV1Api.search(term, 0, signal) : Promise.resolve(null), [term, !!value, groupId]);
  const details = useSessionQuery(signal => groupId !== null && !value
    ? catalogV1Api.group(groupId, signal) : Promise.resolve(null), [groupId, !!value]);

  if (value) return <View style={ui.card}>
    <Text style={ui.muted}>Produkt</Text><Text style={ui.heading}>{value.group}</Text>
    <Text style={ui.muted}>Wariant</Text><Text style={ui.text}>{value.variant}</Text>
    <Button title="Zmień produkt lub wariant" secondary onPress={() => onSelect(null)} />
  </View>;

  const group = details.data;
  if (groupId !== null) return <View style={ui.card}>
    <Text accessibilityRole="header" style={ui.heading}>Wybierz wariant</Text>
    {details.loading && <ActivityIndicator accessibilityLabel="Pobieranie wariantów" />}
    {details.error && <><Notice>{details.error}</Notice><Button secondary title="Ponów pobieranie wariantów" onPress={details.reload} /></>}
    {group && <Text style={ui.text}>{group.group.name}</Text>}
    {group?.products.map(product => {
      const option = reportProduct(group.group.name, product);
      return <Button key={option.id} title={option.variant} secondary onPress={() => onSelect(option)} />;
    })}
    {group?.products.length === 0 && <Notice>Brak wariantów tego produktu.</Notice>}
    <Button title="Wróć do wyników wyszukiwania" secondary onPress={() => setGroupId(null)} />
  </View>;

  const showResults = term.length >= 2 && term === query.trim();
  return <View style={ui.card}>
    <Field label="Szukaj produktu w katalogu" placeholder="Np. mleko 3,2%" value={query} onChangeText={setQuery} />
    {showResults && search.loading && <ActivityIndicator accessibilityLabel="Wyszukiwanie produktów" />}
    {showResults && search.error && <><Notice>{search.error}</Notice><Button secondary title="Ponów wyszukiwanie" onPress={search.reload} /></>}
    {showResults && search.data?.items.length === 0 && <Notice>Brak produktów. Wpisz inną nazwę.</Notice>}
    {showResults && search.data?.items.map(item => <Button key={item.group_id} title={item.name} secondary onPress={() => setGroupId(item.group_id)} />)}
  </View>;
}
