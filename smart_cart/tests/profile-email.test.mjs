import test from 'node:test';
import assert from 'node:assert/strict';
import { createAuthService } from '../src/features/auth/service.ts';

const user = { id: 'existing-account', email: 'old@example.invalid', email_confirmed_at: '2026-01-01' };
const oldSession = { user, access_token: 'old-token' };
const newEmail = 'new@example.invalid';
const verified = account => ({ data: { session: { user: account, access_token: 'replacement-token' }, user: account }, error: null });
const pending = { data: { session: null, user: null }, error: null };

async function setup(verifyOtp) {
  let session = oldSession;
  const saved = [];
  const client = {
    getSession: async () => ({ data: { session }, error: null }),
    getUser: async () => ({ data: { user }, error: null }),
    updateUser: async () => ({ error: null }),
    setSession: async tokens => { saved.push(tokens); throw new Error('Unexpected session update'); },
    signOut: async () => { session = null; return { error: null }; },
  };
  const service = createAuthService(() => client, { getEmailVerifier: () => ({ verifyOtp }) });
  await service.initialize();
  await service.requestEmailChange(newEmail);
  return { service, saved };
}

test('zmiana email odrzuca sesję otrzymaną już po pierwszym kodzie', async () => {
  const { service, saved } = await setup(async () => verified({ ...user, email: newEmail }));
  const result = await service.verifyEmailChangeCode('new', '123456');
  assert.equal(result.error.code, 'configuration_error');
  assert.equal(service.getState().user.email, user.email);
  assert.deepEqual(saved, []);
});

test('zmiana email po dwóch kodach odrzuca sesję innego konta', async () => {
  let first = true;
  const { service, saved } = await setup(async () => {
    if (!first) return verified({ ...user, id: 'another-account', email: newEmail });
    first = false;
    return pending;
  });
  assert.deepEqual(await service.verifyEmailChangeCode('current', '123456'), { ok: true, data: { status: 'pending' } });
  const result = await service.verifyEmailChangeCode('new', '654321');
  assert.equal(result.error.code, 'configuration_error');
  assert.equal(service.getState().user.id, user.id);
  assert.deepEqual(saved, []);
});

test('wylogowanie w trakcie weryfikacji kodu nie przywraca sesji', async () => {
  let finish;
  let started;
  const received = new Promise(resolve => { started = resolve; });
  const { service, saved } = await setup(async ({ email }) => {
    if (email === user.email) return pending;
    return new Promise(resolve => { finish = resolve; started(); });
  });
  await service.verifyEmailChangeCode('current', '123456');
  const verifying = service.verifyEmailChangeCode('new', '654321');
  await received;
  const logout = service.signOut();
  finish(verified({ ...user, email: newEmail }));
  assert.equal((await verifying).error.code, 'cancelled');
  await logout;
  assert.deepEqual(service.getState(), { status: 'signedOut' });
  assert.deepEqual(saved, []);
});
