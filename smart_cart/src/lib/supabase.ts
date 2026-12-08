import 'react-native-url-polyfill/auto';
import AsyncStorage from '@react-native-async-storage/async-storage';
import { createClient, type SupabaseClient } from '@supabase/supabase-js';
import { Platform } from 'react-native';
import { createSessionStorage, type AuthStorage } from '../features/auth/storage';
import { createPasswordRequests } from '../features/auth/passwordRequests';
import { createTimeoutFetch } from '../features/auth/timeoutFetch';

const storageKey = `smartcart-${(process.env.EXPO_PUBLIC_SUPABASE_URL ?? 'missing').replace(/[^a-z0-9]/gi, '-')}-auth`;
const browserStorage: AuthStorage = {
  async getItem(key) { return window.localStorage.getItem(key); },
  async setItem(key, value) { window.localStorage.setItem(key, value); },
  async removeItem(key) { window.localStorage.removeItem(key); },
};
export const sessionStorage = createSessionStorage(
  Platform.OS === 'web' ? browserStorage : AsyncStorage,
  storageKey,
);

export const passwordRequests = createPasswordRequests(createTimeoutFetch());

let client: SupabaseClient | undefined;
let emailVerificationClient: SupabaseClient | undefined;

/** Weryfikacja OTP może zwrócić sesję. Sprawdzamy ją przed zapisaniem w sesji aplikacji. */
export function getEmailVerificationClient(): SupabaseClient | null {
  if (emailVerificationClient) return emailVerificationClient;
  const url = process.env.EXPO_PUBLIC_SUPABASE_URL;
  const key = process.env.EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key || !getSupabase()) return null;
  emailVerificationClient = createClient(url, key, {
    global: { fetch: passwordRequests.fetch },
    auth: { storageKey: `${storageKey}-email-verification`, persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
  });
  return emailVerificationClient;
}

/** Klient przechowujący sesję aplikacji. */
export function getSupabase(): SupabaseClient | null {
  if (client) return client;

  const url = process.env.EXPO_PUBLIC_SUPABASE_URL;
  const key = process.env.EXPO_PUBLIC_SUPABASE_PUBLISHABLE_KEY;
  if (!url || !key || !/^https?:\/\//.test(url)) return null;

  try {
    client = createClient(url, key, {
      global: { fetch: passwordRequests.fetch },
      auth: {
        storage: sessionStorage,
        storageKey,
        persistSession: true,
        // WWW: widoczność obsługuje SDK. Native: ticker uruchamia AppState po restore.
        autoRefreshToken: Platform.OS === 'web',
        detectSessionInUrl: false,
      },
    });
    return client;
  } catch {
    return null;
  }
}
