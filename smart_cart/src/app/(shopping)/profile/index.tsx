import { useCallback, useRef, useState } from 'react';
import { router, useFocusEffect } from 'expo-router';
import { SymbolView } from 'expo-symbols';
import { KeyboardAvoidingView, Platform, Text, View } from 'react-native';
import { Button, Field, Notice, Screen, useUI } from '@/components/ui/Controls';
import { checklistIcon } from '@/components/ui/shoppingIcons';
import { useTheme } from '@/features/theme/ThemeProvider';
import { useAuth } from '@/features/auth';
import { authPolicy } from '@/features/auth/service';
import { useSessionKey } from '@/features/catalog/hooks';

export default function ProfileScreen() {
  const key = useSessionKey();
  return key ? <Profile key={key} /> : null;
}
function Profile() {
  const auth = useAuth();
  const ui = useUI();
  const { colors } = useTheme();
  const [editing, setEditing] = useState(false);
  const [password, setPassword] = useState('');
  const [repeat, setRepeat] = useState('');
  const [code, setCode] = useState('');
  const [sent, setSent] = useState(false);
  const [busy, setBusy] = useState(false);
  const [message, setMessage] = useState<string | null>(null);
  const request = useRef<AbortController | null>(null);
  const clear = useCallback(() => { setPassword(''); setRepeat(''); setCode(''); }, []);
  useFocusEffect(useCallback(() => () => {
    request.current?.abort(); request.current = null; clear(); setEditing(false); setBusy(false); setSent(false); setMessage(null);
  }, [clear]));
  async function perform(kind: 'send' | 'save') {
    if (request.current) return;
    if (kind === 'save') {
      if (password.length < authPolicy.minimumPasswordLength) { setMessage('Hasło musi mieć co najmniej 8 znaków.'); return; }
      if (password !== repeat) { setMessage('Hasła nie są takie same.'); return; }
      if (!/^\d{6}$/.test(code)) { setMessage('Wpisz 6-cyfrowy kod z wiadomości email.'); return; }
    }
    const controller = new AbortController(); request.current = controller;
    setBusy(true); setMessage(null);
    const result = kind === 'send' ? await auth.sendPasswordChangeCode(controller.signal) : await auth.changePassword(password, code, controller.signal);
    if (controller.signal.aborted) return;
    request.current = null; setBusy(false);
    if (!result.ok) { setMessage(result.error.message); return; }
    if (kind === 'send') { setSent(true); setMessage('Kod wysłany. Sprawdź email. Ponowne wysłanie jest możliwe po 60 sekundach.'); }
    else { clear(); setSent(false); setEditing(false); setMessage('Hasło zostało zmienione. Pozostajesz zalogowany.'); }
  }
  function cancel() {
    const pending = !!request.current;
    request.current?.abort(); request.current = null; clear(); setEditing(false); setBusy(false); setSent(false);
    setMessage(pending ? 'Zamknięto formularz. Wysłanego żądania nie można cofnąć — hasło mogło już zostać zmienione.' : null);
  }
  return <KeyboardAvoidingView style={{ flex: 1 }} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
    <Screen title="Mój profil">
      {auth.state.status === 'signedIn' && <View style={[ui.card, { flexDirection: 'row', alignItems: 'center' }]}>
        <View style={{ flex: 1, minWidth: 0, gap: 4 }}>
          <Text style={ui.muted}>Email</Text>
          <Text selectable style={ui.heading}>{auth.state.user.email}</Text>
        </View>
        <Button secondary title="Zmień adres email" onPress={() => router.push('/profile/change-email')} />
      </View>}
      <Button secondary title="Ulubione" onPress={() => router.navigate('/favorites')}
        icon={<SymbolView name={{ ios: 'heart', android: 'favorite_border', web: 'favorite_border' }} size={20} tintColor={colors.link} />} />
      <Button secondary title="Listy zakupów" onPress={() => router.navigate('/shopping-lists')}
        icon={<SymbolView name={checklistIcon} size={20} tintColor={colors.link} />} />
      <Button secondary title="Moje zgłoszenia" onPress={() => router.navigate('/my-price-reports')} />
      {!editing ? <Button title="Zmień hasło" onPress={() => { setEditing(true); setMessage(null); }}
        icon={<SymbolView name={{ ios: 'lock', android: 'lock', web: 'lock' }} size={20} tintColor={colors.onPrimary} />} /> : <View style={ui.card}>
        <Text style={ui.heading}>Zmiana hasła</Text>
        <Text style={ui.text}>Wyślij kod potwierdzenia na email konta. Po zapisaniu nowego hasła pozostaniesz zalogowany.</Text>
        <Button secondary title={sent ? 'Wyślij kod ponownie' : 'Wyślij kod potwierdzenia'} busy={busy} onPress={() => void perform('send')} />
        {sent && <>
          <Field label="Kod potwierdzenia" value={code} onChangeText={setCode} keyboardType="number-pad" maxLength={6} autoComplete="one-time-code" editable={!busy} />
          <Field label="Nowe hasło" value={password} onChangeText={setPassword} secureTextEntry autoCapitalize="none" autoCorrect={false} editable={!busy} />
          <Field label="Powtórz nowe hasło" value={repeat} onChangeText={setRepeat} secureTextEntry autoCapitalize="none" autoCorrect={false} editable={!busy} />
          <Button title="Zapisz nowe hasło" busy={busy} onPress={() => void perform('save')} />
        </>}
        <Button secondary title="Anuluj zmianę hasła" onPress={cancel} />
      </View>}
      {message && <Notice>{message}</Notice>}
      <Button secondary title="Wyloguj się" onPress={() => { cancel(); void auth.signOut(); }}
        icon={<SymbolView name={{ ios: 'rectangle.portrait.and.arrow.right', android: 'logout', web: 'logout' }} size={20} tintColor={colors.link} />} />
    </Screen>
  </KeyboardAvoidingView>;
}
