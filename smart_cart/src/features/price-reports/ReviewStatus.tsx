import { Text } from 'react-native';
import { useTheme } from '@/features/theme/ThemeProvider';
import { statusLabel, type ReviewStatus as Status } from './reviewDemo';

export function ReviewStatus({ status }: { status: Status }) {
  const { colors } = useTheme();
  const warning = status === 'supplement';
  return <Text accessibilityLiveRegion="polite" style={{
    alignSelf: 'flex-start', borderRadius: 8, paddingVertical: 4, paddingHorizontal: 8, fontWeight: '700', fontSize: 12,
    backgroundColor: warning ? colors.warning : colors.secondary,
    color: warning ? colors.warningText : status === 'rejected' ? colors.danger : colors.link,
  }}>{statusLabel[status]}</Text>;
}
