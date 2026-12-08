import { AppState, Platform } from 'react-native';
import { getEmailVerificationClient, getSupabase, sessionStorage, passwordRequests } from '../../lib/supabase';
import { createAuthService } from './service';

export const authService = createAuthService(() => getSupabase()?.auth ?? null, {
  storage: sessionStorage,
  passwordRequests,
  getEmailVerifier: () => getEmailVerificationClient()?.auth ?? null,
  lifecycle: Platform.OS === 'web' ? undefined : {
    getState: () => AppState.currentState ?? null,
    subscribe(listener) {
      const subscription = AppState.addEventListener('change', listener);
      return () => subscription.remove();
    },
  },
});
