const assert = require('node:assert/strict');

const API = process.env.API_BASE_URL || 'http://127.0.0.1:3000/api/v1';
const MAILPIT = process.env.MAILPIT_API_URL || 'http://127.0.0.1:8025';

async function jsonRequest(url, options = {}) {
  const response = await fetch(url, {
    ...options,
    headers: {
      ...(options.body ? { 'content-type': 'application/json' } : {}),
      ...(options.token ? { authorization: `Bearer ${options.token}` } : {}),
      ...options.headers,
    },
    body: options.body ? JSON.stringify(options.body) : undefined,
  });
  const text = await response.text();
  let data;
  try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  return { response, data };
}

async function waitFor(check, label, timeoutMs = 60000) {
  const deadline = Date.now() + timeoutMs;
  let lastError;
  while (Date.now() < deadline) {
    try {
      const value = await check();
      if (value) return value;
    } catch (error) {
      lastError = error;
    }
    await new Promise((resolve) => setTimeout(resolve, 1000));
  }
  throw new Error(`Timed out waiting for ${label}: ${lastError?.message || 'not ready'}`);
}

async function main() {
  await waitFor(async () => {
    const { response, data } = await jsonRequest(`${API}/health`);
    return response.ok && data?.status === 'ok';
  }, 'NOVA API health');

  await waitFor(async () => {
    const response = await fetch(`${MAILPIT}/api/v1/messages?limit=1`);
    return response.ok;
  }, 'Mailpit email test service');

  const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const email = `nova.integration.${suffix}@example.test`;
  const password = 'NOVA-Integration-Pass-2026!';
  const username = `nova_${suffix.replace(/[^a-z0-9_]/gi, '').slice(-20)}`;

  const registration = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email, password, displayName: 'NOVA Integration', username },
  });
  assert.equal(registration.response.status, 201, JSON.stringify(registration.data));
  assert.equal(registration.data?.user?.status, 'PENDING');
  console.log('PASS: registration persists a pending user through the real API');

  const verificationCode = await waitFor(async () => {
    const listResponse = await fetch(`${MAILPIT}/api/v1/messages?limit=20`);
    if (!listResponse.ok) return null;
    const list = await listResponse.json();
    const message = (list.messages || []).find((item) =>
      (item.To || []).some((recipient) => recipient.Address?.toLowerCase() === email.toLowerCase()),
    );
    if (!message) return null;
    const detailResponse = await fetch(`${MAILPIT}/api/v1/message/${encodeURIComponent(message.ID)}`);
    if (!detailResponse.ok) return null;
    const detail = await detailResponse.json();
    const match = String(detail.Text || '').match(/security code is (\d{6})/i);
    return match?.[1] || null;
  }, 'registration verification email');

  const verification = await jsonRequest(`${API}/auth/verify-email`, {
    method: 'POST',
    body: { email, code: verificationCode },
  });
  assert.equal(verification.response.status, 201, JSON.stringify(verification.data));
  console.log('PASS: email verification consumes the emailed one-time code');

  const login = await jsonRequest(`${API}/auth/login`, {
    method: 'POST',
    body: { email, password },
  });
  assert.equal(login.response.status, 201, JSON.stringify(login.data));
  assert.ok(login.data?.accessToken, 'login must return an access token');
  assert.ok(login.data?.refreshToken, 'login must return a refresh token');
  console.log('PASS: login creates a persisted session and returns JWT credentials');

  const unauthorized = await jsonRequest(`${API}/auth/me`);
  assert.equal(unauthorized.response.status, 401);
  console.log('PASS: protected API rejects requests without a bearer token');

  const me = await jsonRequest(`${API}/auth/me`, { token: login.data.accessToken });
  assert.equal(me.response.status, 200, JSON.stringify(me.data));
  assert.equal(me.data?.userId, registration.data.user.id);
  console.log('PASS: JWT authentication resolves the active user from PostgreSQL');

  const profile = await jsonRequest(`${API}/users/me/profile`, { token: login.data.accessToken });
  assert.equal(profile.response.status, 200, JSON.stringify(profile.data));
  assert.equal(profile.data?.username, username);
  console.log('PASS: authenticated profile API returns the registered profile');

  const content = await jsonRequest(`${API}/content`, {
    method: 'POST',
    token: login.data.accessToken,
    body: { type: 'POST', body: 'NOVA real API integration test content' },
  });
  assert.equal(content.response.status, 201, JSON.stringify(content.data));
  assert.equal(content.data?.status, 'DRAFT');
  console.log('PASS: authenticated content creation writes to PostgreSQL');

  const list = await jsonRequest(`${API}/content/me`, { token: login.data.accessToken });
  assert.equal(list.response.status, 200, JSON.stringify(list.data));
  assert.ok(Array.isArray(list.data));
  assert.ok(list.data.some((item) => item.id === content.data.id));
  console.log('PASS: content listing reads the persisted record');

  const invalidLogin = await jsonRequest(`${API}/auth/login`, {
    method: 'POST',
    body: { email, password: 'incorrect-password-123' },
  });
  assert.equal(invalidLogin.response.status, 401);
  console.log('PASS: invalid password is rejected');

  const rotated = await jsonRequest(`${API}/auth/refresh`, {
    method: 'POST',
    body: { refreshToken: login.data.refreshToken },
  });
  assert.equal(rotated.response.status, 201, JSON.stringify(rotated.data));
  assert.ok(rotated.data?.accessToken && rotated.data?.refreshToken);
  console.log('PASS: refresh token rotation succeeds');

  const replay = await jsonRequest(`${API}/auth/refresh`, {
    method: 'POST',
    body: { refreshToken: login.data.refreshToken },
  });
  assert.equal(replay.response.status, 401);
  console.log('PASS: previously rotated refresh token cannot be reused');

  console.log('NOVA REAL API INTEGRATION: ALL CHECKS PASSED');
}

main().catch((error) => {
  console.error('NOVA REAL API INTEGRATION FAILED');
  console.error(error);
  process.exitCode = 1;
});
