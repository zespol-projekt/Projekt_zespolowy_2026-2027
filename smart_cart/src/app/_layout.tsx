import { Stack } from 'expo-router';
import { AuthProvider } from '@/features/auth';
import { ReviewDemoProvider } from '@/features/price-reports/ReviewDemoProvider';
import { ThemeProvider, useTheme } from '@/features/theme/ThemeProvider';

export default function RootLayout() {
  return <ThemeProvider><AuthProvider><ReviewDemoProvider><RootStack /></ReviewDemoProvider></AuthProvider></ThemeProvider>;
}

function RootStack() {
  const { colors } = useTheme();
  return <Stack screenOptions={{ headerShown: false, animation: 'none', contentStyle: { backgroundColor: colors.background } }} />;
}
