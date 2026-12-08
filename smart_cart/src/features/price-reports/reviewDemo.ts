import type { ImagePickerAsset } from 'expo-image-picker';

export type ReviewStatus = 'pending' | 'supplement' | 'approved' | 'rejected' | 'published';
export const statusLabel: Record<ReviewStatus, string> = {
  pending: 'W weryfikacji',
  supplement: 'Do uzupełnienia',
  approved: 'Zatwierdzone · czeka na publikację',
  rejected: 'Odrzucone',
  published: 'Opublikowane',
};

export const demoOffer = {
  product: 'Mleko Łaciate UHT',
  variant: '3,2% · 1 l',
  chain: 'Lidl',
  condition: 'Z kartą Lidl Plus',
};

export type DemoReport = {
  id: string;
  kind: 'receipt' | 'shelf';
  observedAt: string;
  price: number;
  status: ReviewStatus;
  note?: string;
  attachment?: ImagePickerAsset;
};

export type ReviewState = { reports: DemoReport[]; catalog: { price: number; observedAt: string } };
export const initialReview: ReviewState = {
  reports: [
    { id: 'SC-1043', kind: 'receipt', observedAt: '2026-12-08', price: 3.49, status: 'pending' },
    { id: 'SC-1042', kind: 'shelf', observedAt: '2026-12-08', price: 3.49, status: 'pending' },
  ],
  catalog: { price: 3.99, observedAt: '2026-12-05' },
};

export const reportKind = (kind: DemoReport['kind']) => kind === 'receipt' ? 'Paragon' : 'Błędna cena';
export const reviewDate = (date: string) => date.split('-').reverse().join('.');

type ReviewAction = { id: string } & (
  | { type: 'approve' | 'publish' }
  | { type: 'request' | 'reject'; note: string }
  | { type: 'supplement'; attachment: ImagePickerAsset }
);

export function updateReview(state: ReviewState, action: ReviewAction): ReviewState {
  const report = state.reports.find(row => row.id === action.id);
  if (!report) return state;
  const replace = (next: DemoReport, catalog = state.catalog) => ({
    reports: state.reports.map(row => row.id === next.id ? next : row), catalog,
  });
  if (action.type === 'publish' && report.status === 'approved' && report.observedAt >= state.catalog.observedAt) {
    return replace({ ...report, status: 'published' }, { price: report.price, observedAt: report.observedAt });
  }
  if (action.type === 'supplement' && report.status === 'supplement') {
    return replace({ ...report, status: 'pending', attachment: action.attachment, note: undefined });
  }
  if (report.status !== 'pending') return state;
  if (action.type === 'approve') return replace({ ...report, status: 'approved', note: undefined });
  if ((action.type === 'request' || action.type === 'reject') && action.note.trim()) {
    return replace({ ...report, status: action.type === 'request' ? 'supplement' : 'rejected', note: action.note.trim() });
  }
  return state;
}
