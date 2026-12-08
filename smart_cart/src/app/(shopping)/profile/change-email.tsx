import { router, useFocusEffect } from 'expo-router';
import { useCallback, useState } from 'react';
import { KeyboardAvoidingView, Platform, Text, View } from 'react-native';
import { Button, Field, Notice, Screen, useUI } from '@/components/ui/Controls';
import { useAuth } from '@/features/auth';
import { authPolicy } from '@/features/auth/service';
import type { EmailChangeAddresses } from '@/features/auth/types';
import { useSessionAction, useSessionKey } from '@/features/catalog/hooks';

type Step = { status: 'address' } | { status: 'current' | 'new'; addresses: EmailChangeAddresses } | { status: 'done'; email: string };

export default function ChangeEmailScreen() {
  const key = useSessionKey();
  return key ? <ChangeEmail key={key} /> : null;
}

function ChangeEmail() {
  const auth = useAuth();
  const ui = useUI();
  const action = useSessionAction();
  const [step, setStep] = useState<Step>({ status: 'address' });
  const [draft, setDraft] = useState('');
  const [code, setCode] = useState('');
  const clearCode = useCallback(() => { setCode(''); }, []);
  useFocusEffect(useCallback(() => clearCode, [clearCode]));

  const send = (email: string) => void action.run(async signal => {
    const result = await auth.requestEmailChange(email, signal);
    if (!result.ok) throw new Error(result.error.message);
    return result.data;
  }, addresses => {
    clearCode();
    setStep({ status: 'current', addresses });
  });

  function verify() {
    if (step.status !== 'current' && step.status !== 'new') return;
    const { status, addresses } = step;
    void action.run(async signal => {
      const result = await auth.verifyEmailChangeCode(status, code, signal);
      if (!result.ok) throw new Error(result.error.message);
      return result.data;
    }, result => {
      clearCode();
      setStep(result.status === 'changed' ? { status: 'done', email: result.email } : { status: 'new', addresses });
    });
  }

  const returnToProfile = () => router.dismissTo('/profile');
  const codeStep = step.status === 'current' || step.status === 'new' ? step : null;
  const firstCode = codeStep?.status === 'current';
  return <KeyboardAvoidingView style={{ flex: 1 }} behavior={Platform.OS === 'ios' ? 'padding' : undefined}>
    <Screen title="Zmiana adresu email">
      {step.status === 'address' && <View style={ui.card}>
        <Field label="Nowy adres email" keyboardType="email-address" autoCapitalize="none" autoCorrect={false} autoComplete="email"
          value={draft} onChangeText={setDraft} maxLength={255} editable={!action.busy} />
        <Button title="Wyślij kody na oba adresy" busy={action.busy} disabled={!draft.trim()} onPress={() => send(draft)} />
      </View>}
      {codeStep && <View style={ui.card}>
        <Text accessibilityRole="header" accessibilityLiveRegion="polite" style={ui.heading}>
          {firstCode ? 'Krok 1 z 2 · Dotychczasowy email' : 'Krok 2 z 2 · Nowy email'}
        </Text>
        <Text style={ui.text}>Wpisz kod z wiadomości wysłanej na {firstCode ? codeStep.addresses.currentEmail : codeStep.addresses.newEmail}.</Text>
        <Field key={codeStep.status} label={firstCode ? 'Kod z dotychczasowego adresu' : 'Kod z nowego adresu'}
          value={code} keyboardType="number-pad" maxLength={authPolicy.codeLength} editable={!action.busy} onChangeText={setCode} />
        <Button title={firstCode ? 'Przejdź dalej' : 'Potwierdź zmianę adresu'} busy={action.busy}
          disabled={code.length !== authPolicy.codeLength} onPress={verify} />
        <Button secondary title="Wyślij oba kody ponownie" disabled={action.busy} onPress={() => send(codeStep.addresses.newEmail)} />
        <Button secondary title="Wpisz inny adres" disabled={action.busy} onPress={() => {
          setDraft(codeStep.addresses.newEmail); setStep({ status: 'address' }); clearCode(); action.setMessage(null);
        }} />
      </View>}
      {step.status === 'done' && <Notice>Adres email został zmieniony na {step.email}. Użyj go przy następnym logowaniu.</Notice>}
      {action.message && <Notice>{action.message}</Notice>}
      <Button secondary title="Wróć do profilu" disabled={action.busy} onPress={returnToProfile} />
    </Screen>
  </KeyboardAvoidingView>;
}
