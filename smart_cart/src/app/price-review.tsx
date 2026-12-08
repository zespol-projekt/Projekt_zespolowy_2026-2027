import { Redirect, Stack } from 'expo-router';
import { ActivityIndicator, Image, Platform, StyleSheet, Text, View } from 'react-native';
import { SafeAreaView } from 'react-native-safe-area-context';
import { Button, Notice, useUI } from '@/components/ui/Controls';
import { useAuth } from '@/features/auth';
import AuthScreen from '@/features/auth/AuthScreen';
import ReviewQueueScreen from '@/features/price-reports/ReviewQueueScreen';
import { useTheme } from '@/features/theme/ThemeProvider';

export default function PriceReviewPage() {
  if (Platform.OS !== 'web') return <Redirect href="/" />;
  return <ReviewSite />;
}

function ReviewSite() {
  const { state, retrySession, signOut } = useAuth();
  const { colors, ready } = useTheme();
  const ui = useUI();
  const signedIn = state.status === 'signedIn';
  return <SafeAreaView style={[styles.page, { backgroundColor: colors.background }]}>
    <Stack.Screen options={{ title: 'SMARTCART · Panel weryfikacji' }} />
    <View style={styles.site}>
      <View style={[styles.header, { borderBottomColor: colors.border }]}>
        <Image source={require('@/assets/images/header-logo.png')} resizeMode="contain" accessibilityLabel="SMARTCART" style={styles.logo} />
        {signedIn && <Button secondary title="Wyloguj się z panelu" onPress={() => { void signOut(); }} />}
      </View>
      {signedIn && ready ? <ReviewQueueScreen /> : <View style={styles.auth}>
        <Text accessibilityRole="header" style={[ui.title, styles.title]}>Panel weryfikacji zgłoszeń cen</Text>
        {state.status === 'initializing' || !ready ? <ActivityIndicator accessibilityLabel="Sprawdzanie sesji" />
          : state.status === 'error' ? <><Notice>{state.error.message}</Notice>
            <Button title="Spróbuj ponownie" onPress={() => { void retrySession(); }} /></>
          : <AuthScreen />}
      </View>}
    </View>
  </SafeAreaView>;
}

const styles = StyleSheet.create({
  page: { flex: 1, alignItems: 'center' },
  site: { flex: 1, width: '100%', maxWidth: 1400 },
  header: { flexDirection: 'row', flexWrap: 'wrap', justifyContent: 'space-between', alignItems: 'center', padding: 14, gap: 8, borderBottomWidth: 1 },
  logo: { width: 176, height: 45 },
  auth: { flex: 1, width: '100%', maxWidth: 640, alignSelf: 'center', gap: 12, padding: 12 },
  title: { textAlign: 'center' },
});
