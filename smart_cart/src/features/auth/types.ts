export type AuthUser = {
  id: string;
  email: string;
};

// Kody aplikacji; implementacja mapuje na nie błędy Supabase.
export type AuthErrorCode =
  | 'invalid_email'
  | 'email_in_use'
  | 'invalid_credentials'
  | 'weak_password'
  | 'reauthentication_required'
  | 'invalid_reauthentication_code'
  | 'current_password_required'
  | 'invalid_or_expired_code'
  | 'rate_limited'
  | 'session_expired'
  | 'network_error'
  | 'service_unavailable'
  | 'configuration_error'
  | 'cancelled'
  | 'unknown';

export type AuthError = {
  code: AuthErrorCode;
  /** Bezpieczny komunikat po polsku, bez surowej odpowiedzi Supabase. */
  message: string;
  /** Tylko jeśli serwer podał czas oczekiwania. */
  retryAfterSeconds?: number;
};

export type AuthResult<T = void> =
  | { ok: true; data: T }
  | { ok: false; error: AuthError };

// Wyłącznie signedIn uprawnia UI do otwarcia chronionych ekranów.
export type AuthState =
  | { status: 'initializing' }
  | { status: 'signedOut' }
  | { status: 'signedIn'; user: AuthUser }
  | { status: 'recovery'; phase: 'verifyingCode' | 'settingPassword' }
  | { status: 'error'; error: AuthError };

export type SignupPending = { status: 'confirmationRequired'; email: string };
export type SignInResult = { status: 'signedIn' } | SignupPending;
export type SignupVerificationResult =
  | { status: 'signedIn' }
  | { status: 'signInRequired' };

export type EmailChangeSide = 'current' | 'new';
export type EmailChangeAddresses = { currentEmail: string; newEmail: string };
export type EmailChangeVerification = { status: 'pending' } | { status: 'changed'; email: string };

export interface AuthActions {
  signUp(email: string, password: string): Promise<AuthResult<SignupPending>>;
  verifySignupCode(email: string, code: string): Promise<AuthResult<SignupVerificationResult>>;
  resendSignupCode(email: string): Promise<AuthResult>;
  signIn(email: string, password: string): Promise<AuthResult<SignInResult>>;
  sendPasswordResetCode(email: string): Promise<AuthResult>;
  verifyPasswordResetCode(email: string, code: string): Promise<AuthResult>;
  setNewPassword(password: string): Promise<AuthResult>;
  sendPasswordChangeCode(signal?: AbortSignal): Promise<AuthResult>;
  changePassword(password: string, nonce: string, signal?: AbortSignal): Promise<AuthResult>;
  requestEmailChange(email: string, signal?: AbortSignal): Promise<AuthResult<EmailChangeAddresses>>;
  verifyEmailChangeCode(side: EmailChangeSide, code: string, signal?: AbortSignal): Promise<AuthResult<EmailChangeVerification>>;
  signOut(): Promise<AuthResult>;
  cancelOperation(): Promise<AuthResult>;
  retrySession(): Promise<AuthResult>;
}

/** Wynik useAuth(); tokeny nie należą do kontraktu formularzy. */
export type AuthContextValue = AuthActions & { state: AuthState; accountNotice: string | null; clearAccountNotice(): void };

/** Wewnętrzny kontrakt dla pobierania danych, nie dla ekranów ani mapy. */
export interface AuthSessionAccess {
  /** Opaque klucz bieżącego logowania; null blokuje dane. Zwykły refresh go nie zmienia. */
  getSessionKey(): string | null;
  subscribe(listener: () => void): () => void;
  getAccessToken(): Promise<AuthResult<string>>;
  refreshAfterUnauthorized(rejectedToken: string): Promise<AuthResult<string>>;
  invalidateSession(rejectedToken: string): Promise<AuthResult>;
}
