const assert = require('node:assert/strict');
const { PrismaClient } = require('@prisma/client');
const prisma = new PrismaClient();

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

async function getVerificationCode(email) {
  return waitFor(async () => {
    const listResponse = await fetch(`${MAILPIT}/api/v1/messages?limit=50`);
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
  }, `verification email for ${email}`);
}

function isoDateWithOffset(years, days = 0) {
  const now = new Date();
  return new Date(Date.UTC(now.getUTCFullYear() - years, now.getUTCMonth(), now.getUTCDate() + days))
    .toISOString()
    .slice(0, 10);
}

async function main() {
  await waitFor(async () => {
    const { response, data } = await jsonRequest(`${API}/health`);
    return response.ok && data?.status === 'ok';
  }, 'WINNA API health');

  await waitFor(async () => {
    const response = await fetch(`${MAILPIT}/api/v1/messages?limit=1`);
    return response.ok;
  }, 'Mailpit email test service');

  const suffix = `${Date.now()}-${Math.random().toString(36).slice(2, 8)}`;
  const email = `winna.integration.${suffix}@example.test`;
  const password = 'Winna-Test9!Pass';
  const dateOfBirth = '2000-01-01';
  const under14Date = isoDateWithOffset(14, 1);
  const age14Date = isoDateWithOffset(14);
  const username = `winna_${suffix.replace(/[^a-z0-9_]/gi, '').slice(-20)}`;

  const underageAttempt = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email: `underage.${suffix}@example.test`, password, displayName: 'Underage Test', username: `under_${username.slice(-18)}`, dateOfBirth: '2015-01-01', termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(underageAttempt.response.status, 400, JSON.stringify(underageAttempt.data));
  const under14Attempt = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email: `under14.${suffix}@example.test`, password, displayName: 'Under 14 Test', username: `under14_${username.slice(-17)}`, dateOfBirth: under14Date, termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(under14Attempt.response.status, 400, JSON.stringify(under14Attempt.data));
  const age14Attempt = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email: `age14.${suffix}@example.test`, password, displayName: 'Age 14 Test', username: `age14_${username.slice(-18)}`, dateOfBirth: age14Date, termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(age14Attempt.response.status, 201, JSON.stringify(age14Attempt.data));
  const futureBirthDateAttempt = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email: `future.${suffix}@example.test`, password, displayName: 'Future Date Test', username: `future_${username.slice(-17)}`, dateOfBirth: '2099-01-01', termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(futureBirthDateAttempt.response.status, 400, JSON.stringify(futureBirthDateAttempt.data));
  console.log('PASS: API rejects under-14 and future birth dates, and accepts age 14');

  const registration = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email, password, displayName: 'WINNA Integration', username, dateOfBirth, termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(registration.response.status, 201, JSON.stringify(registration.data));
  assert.equal(registration.data?.user?.status, 'PENDING');
  console.log('PASS: registration persists a pending user through the real API');

  // Verify expiry and the five-attempt ceiling against the persisted OTP rows.
  // These fixtures use the generated Prisma client from this same API package.
  const expiryEmail = `winna.otp.expiry.${suffix}@example.test`;
  const expiryRegistration = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email: expiryEmail, password, displayName: 'OTP Expiry Test', username: `expiry_${username.slice(-16)}`, dateOfBirth, termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(expiryRegistration.response.status, 201, JSON.stringify(expiryRegistration.data));
  const expiryCode = await getVerificationCode(expiryEmail);
  await prisma.verificationCode.updateMany({
    where: { userId: expiryRegistration.data.user.id, purpose: 'EMAIL_VERIFICATION', consumedAt: null },
    data: { expiresAt: new Date(Date.now() - 1000) },
  });
  const expiredCodeAttempt = await jsonRequest(`${API}/auth/verify-email`, {
    method: 'POST',
    body: { email: expiryEmail, code: expiryCode },
  });
  assert.equal(expiredCodeAttempt.response.status, 400, 'expired OTP must be rejected');
  console.log('PASS: expired verification OTP is rejected');

  const attemptsEmail = `winna.otp.attempts.${suffix}@example.test`;
  const attemptsRegistration = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: { email: attemptsEmail, password, displayName: 'OTP Attempts Test', username: `attempts_${username.slice(-14)}`, dateOfBirth, termsAccepted: true, privacyAccepted: true },
  });
  assert.equal(attemptsRegistration.response.status, 201, JSON.stringify(attemptsRegistration.data));
  const attemptsCode = await getVerificationCode(attemptsEmail);
  await prisma.verificationCode.updateMany({
    where: { userId: attemptsRegistration.data.user.id, purpose: 'EMAIL_VERIFICATION', consumedAt: null },
    data: { attempts: 5 },
  });
  const exhaustedCodeAttempt = await jsonRequest(`${API}/auth/verify-email`, {
    method: 'POST',
    body: { email: attemptsEmail, code: attemptsCode },
  });
  assert.equal(exhaustedCodeAttempt.response.status, 400, 'OTP at the five-attempt ceiling must be rejected');
  console.log('PASS: OTP at the five-attempt ceiling is rejected');


  // Exercise the unique-index race: both requests can pass the preflight
  // lookup, but only one may create the same email/username.
  const raceEmail = `winna.registration.race.${suffix}@example.test`;
  const raceUsername = `race_${username.slice(-16)}`;
  const raceBody = {
    email: raceEmail,
    password,
    dateOfBirth,
    termsAccepted: true,
    privacyAccepted: true,
    displayName: 'WINNA Registration Race',
    username: raceUsername,
  };
  const raceResults = await Promise.all([
    jsonRequest(`${API}/auth/register`, { method: 'POST', body: raceBody }),
    jsonRequest(`${API}/auth/register`, { method: 'POST', body: raceBody }),
  ]);
  assert.deepEqual(
    raceResults.map((result) => result.response.status).sort((a, b) => a - b),
    [201, 409],
    JSON.stringify(raceResults.map((result) => ({
      status: result.response.status,
      data: result.data,
    }))),
  );
  console.log('PASS: concurrent duplicate registrations create exactly one account');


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
    assert.match(String(detail.Subject || ''), /verify your WINNA email/i);
    assert.doesNotMatch(String(detail.Subject || ''), /WINNA/i);
    assert.match(String(detail.Text || ''), /WINNA security code/i);
    assert.doesNotMatch(String(detail.Text || ''), /WINNA/i);
    const match = String(detail.Text || '').match(/security code is (\d{6})/i);
    return match?.[1] || null;
  }, 'registration verification email');

  // Two requests racing with the same valid OTP must result in exactly one
  // successful consumption; the other must be rejected as already consumed.
  const verificationResults = await Promise.all([
    jsonRequest(`${API}/auth/verify-email`, { method: 'POST', body: { email, code: verificationCode } }),
    jsonRequest(`${API}/auth/verify-email`, { method: 'POST', body: { email, code: verificationCode } }),
  ]);
  const successfulVerifications = verificationResults.filter((item) => item.response.status === 201);
  const rejectedVerifications = verificationResults.filter((item) => item.response.status === 400);
  assert.equal(successfulVerifications.length, 1, JSON.stringify(verificationResults.map((item) => item.response.status)));
  assert.equal(rejectedVerifications.length, 1, JSON.stringify(verificationResults.map((item) => item.response.status)));
  const verification = successfulVerifications[0];
  assert.ok(verification.data?.accessToken, 'email verification must create an access token');
  assert.ok(verification.data?.refreshToken, 'email verification must create a persisted refresh session');
  const verifiedMe = await jsonRequest(`${API}/auth/me`, { token: verification.data.accessToken });
  assert.equal(verifiedMe.response.status, 200, JSON.stringify(verifiedMe.data));
  assert.equal(verifiedMe.data?.userId, registration.data.user.id);
  console.log('PASS: concurrent OTP replay attempts allow exactly one verification and create one authenticated session');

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
  assert.equal(profile.data?.isAgeRestricted, false, '18+ restriction must default to OFF');
  const enableAgeRestriction = await jsonRequest(`${API}/users/me/profile`, {
    method: 'PATCH',
    token: login.data.accessToken,
    body: { isAgeRestricted: true },
  });
  assert.equal(enableAgeRestriction.response.status, 200, JSON.stringify(enableAgeRestriction.data));
  assert.equal(enableAgeRestriction.data?.isAgeRestricted, true);
  const persistedAgeRestriction = await jsonRequest(`${API}/users/me/profile`, {
    token: login.data.accessToken,
  });
  assert.equal(persistedAgeRestriction.response.status, 200);
  assert.equal(persistedAgeRestriction.data?.isAgeRestricted, true);
  console.log('PASS: 18+ audience restriction defaults OFF and persists when enabled');

  const defaultNotificationPreferences = await jsonRequest(`${API}/notifications/preferences`, {
    token: login.data.accessToken,
  });
  assert.equal(defaultNotificationPreferences.response.status, 200, JSON.stringify(defaultNotificationPreferences.data));
  assert.deepEqual(defaultNotificationPreferences.data, {
    pushSocial: true,
    pushMessages: true,
    pushSystem: true,
  });
  console.log('PASS: notification preferences default to enabled for a new account');

  const updatedNotificationPreferences = await jsonRequest(`${API}/notifications/preferences`, {
    method: 'PATCH',
    token: login.data.accessToken,
    body: { pushSocial: false, pushMessages: false, pushSystem: false },
  });
  assert.equal(updatedNotificationPreferences.response.status, 200, JSON.stringify(updatedNotificationPreferences.data));
  assert.deepEqual(updatedNotificationPreferences.data, {
    pushSocial: false,
    pushMessages: false,
    pushSystem: false,
  });
  const persistedNotificationPreferences = await jsonRequest(`${API}/notifications/preferences`, {
    token: login.data.accessToken,
  });
  assert.equal(persistedNotificationPreferences.response.status, 200);
  assert.deepEqual(persistedNotificationPreferences.data, {
    pushSocial: false,
    pushMessages: false,
    pushSystem: false,
  });
  console.log('PASS: notification preference changes persist in PostgreSQL');


  const content = await jsonRequest(`${API}/content`, {
    method: 'POST',
    token: login.data.accessToken,
    body: { type: 'POST', body: 'WINNA real API integration test content' },
  });
  assert.equal(content.response.status, 201, JSON.stringify(content.data));
  assert.equal(content.data?.status, 'DRAFT');
  console.log('PASS: authenticated content creation writes to PostgreSQL');

  const list = await jsonRequest(`${API}/content/me`, { token: login.data.accessToken });
  assert.equal(list.response.status, 200, JSON.stringify(list.data));
  assert.ok(Array.isArray(list.data));
  assert.ok(list.data.some((item) => item.id === content.data.id));
  console.log('PASS: content listing reads the persisted record');

  const published = await jsonRequest(`${API}/content/${content.data.id}/publish`, {
    method: 'POST',
    token: login.data.accessToken,
  });
  assert.equal(published.response.status, 201, JSON.stringify(published.data));

  const guestFeed = await jsonRequest(`${API}/content/public/feed?limit=20`);
  assert.equal(guestFeed.response.status, 200, JSON.stringify(guestFeed.data));
  assert.equal(guestFeed.data?.items?.some((item) => item.id === content.data.id), false,
    'guest feed must hide content from an account with 18+ restriction enabled');
  const ownerCanStillView = await jsonRequest(`${API}/content/${content.data.id}`, {
    token: login.data.accessToken,
  });
  assert.equal(ownerCanStillView.response.status, 200, JSON.stringify(ownerCanStillView.data));
  const disableAgeRestriction = await jsonRequest(`${API}/users/me/profile`, {
    method: 'PATCH',
    token: login.data.accessToken,
    body: { isAgeRestricted: false },
  });
  assert.equal(disableAgeRestriction.response.status, 200, JSON.stringify(disableAgeRestriction.data));
  const guestFeedAfterDisable = await jsonRequest(`${API}/content/public/feed?limit=20`);
  assert.equal(guestFeedAfterDisable.response.status, 200, JSON.stringify(guestFeedAfterDisable.data));
  assert.ok(guestFeedAfterDisable.data?.items?.some((item) => item.id === content.data.id),
    'public content must return to guest feed after restriction is disabled');
  assert.equal(guestFeedAfterDisable.data?.items?.some((item) => item.id === content.data.id && item.visibility !== 'PUBLIC'), false);
  console.log('PASS: guest feed enforces the 18+ restriction and restores public visibility when OFF');

  const followersOnly = await jsonRequest(`${API}/content`, {
    method: 'POST',
    token: login.data.accessToken,
    body: { type: 'POST', body: 'Followers-only integration fixture', visibility: 'FOLLOWERS', publish: true },
  });
  assert.equal(followersOnly.response.status, 201, JSON.stringify(followersOnly.data));
  const guestFeedAfterRestricted = await jsonRequest(`${API}/content/public/feed`);
  assert.equal(guestFeedAfterRestricted.response.status, 200);
  assert.equal(guestFeedAfterRestricted.data?.items?.some((item) => item.id === followersOnly.data.id), false,
    'guest feed must never include followers-only content');
  console.log('PASS: guest feed excludes followers-only content');

  const invalidGuestFeed = await jsonRequest(`${API}/content/public/feed?limit=999`);
  assert.equal(invalidGuestFeed.response.status, 400);
  console.log('PASS: guest feed validates pagination limits');

  const png = Buffer.from('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/ZQAAAABJRU5ErkJggg==', 'base64');
  const mediaUpload = await jsonRequest(`${API}/media/uploads`, {
    method: 'POST',
    token: login.data.accessToken,
    body: { purpose: 'CONTENT', mimeType: 'image/png', sizeBytes: png.length, filename: 'winna-e2e.png' },
  });
  assert.equal(mediaUpload.response.status, 201, JSON.stringify(mediaUpload.data));
  assert.equal(mediaUpload.data?.asset?.status, 'PENDING');
  console.log('PASS: authenticated media upload creates a pending asset');

  const putResponse = await fetch(mediaUpload.data.uploadUrl, {
    method: 'PUT',
    headers: mediaUpload.data.requiredHeaders,
    body: png,
  });
  assert.ok(putResponse.ok, `presigned object upload failed: ${putResponse.status} ${await putResponse.text()}`);
  console.log('PASS: bytes upload directly to private S3-compatible storage');

  const completedUpload = await jsonRequest(`${API}/media/uploads/${mediaUpload.data.asset.id}/complete`, {
    method: 'POST',
    token: login.data.accessToken,
  });
  assert.equal(completedUpload.response.status, 201, JSON.stringify(completedUpload.data));
  assert.equal(completedUpload.data?.status, 'UPLOADED');
  console.log('PASS: API verifies object metadata and queues media processing');

  const readyMedia = await waitFor(async () => {
    const status = await jsonRequest(`${API}/media/${mediaUpload.data.asset.id}`, {
      token: login.data.accessToken,
    });
    if (!status.response.ok) throw new Error(JSON.stringify(status.data));
    if (status.data?.status === 'REJECTED') throw new Error('Media worker rejected the clean PNG fixture');
    return status.data?.status === 'READY' ? status.data : null;
  }, 'media worker to scan, process, and publish the image', 360000);
  assert.equal(readyMedia.processedMimeType, 'image/webp');
  console.log('PASS: ClamAV scan and image normalization complete; asset is READY');

  const mediaDownload = await jsonRequest(`${API}/media/${mediaUpload.data.asset.id}/download`, {
    token: login.data.accessToken,
  });
  assert.equal(mediaDownload.response.status, 200, JSON.stringify(mediaDownload.data));
  const processedResponse = await fetch(mediaDownload.data.url);
  assert.ok(processedResponse.ok, 'processed media download URL must resolve');
  assert.match(processedResponse.headers.get('content-type') || '', /image\/webp/i);
  console.log('PASS: authenticated download returns only the processed WebP object');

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

  const beforeResetListResponse = await fetch(`${MAILPIT}/api/v1/messages?limit=50`);
  assert.ok(beforeResetListResponse.ok, 'Mailpit must list messages before password recovery');
  const beforeResetList = await beforeResetListResponse.json();
  const previousMessageIds = new Set((beforeResetList.messages || []).map((item) => item.ID));

  const resetRequest = await jsonRequest(`${API}/auth/password/forgot`, {
    method: 'POST',
    body: { email },
  });
  assert.equal(resetRequest.response.status, 201, JSON.stringify(resetRequest.data));
  const resetCode = await waitFor(async () => {
    const listResponse = await fetch(`${MAILPIT}/api/v1/messages?limit=50`);
    if (!listResponse.ok) return null;
    const list = await listResponse.json();
    const message = (list.messages || []).find((item) =>
      !previousMessageIds.has(item.ID) &&
      (item.To || []).some((recipient) => recipient.Address?.toLowerCase() === email.toLowerCase()) &&
      /reset your WINNA password/i.test(String(item.Subject || '')),
    );
    if (!message) return null;
    const detailResponse = await fetch(`${MAILPIT}/api/v1/message/${encodeURIComponent(message.ID)}`);
    if (!detailResponse.ok) return null;
    const detail = await detailResponse.json();
    assert.match(String(detail.Text || ''), /WINNA security code/i);
    const match = String(detail.Text || '').match(/security code is (\d{6})/i);
    return match?.[1] || null;
  }, 'password reset email');
  const newPassword = 'Winna-Reset9!Pass';
  const passwordReset = await jsonRequest(`${API}/auth/password/reset`, {
    method: 'POST',
    body: { email, code: resetCode, newPassword },
  });
  assert.equal(passwordReset.response.status, 201, JSON.stringify(passwordReset.data));
  const oldPasswordLogin = await jsonRequest(`${API}/auth/login`, {
    method: 'POST',
    body: { email, password },
  });
  assert.equal(oldPasswordLogin.response.status, 401, 'old password must stop working after reset');
  const newPasswordLogin = await jsonRequest(`${API}/auth/login`, {
    method: 'POST',
    body: { email, password: newPassword },
  });
  assert.equal(newPasswordLogin.response.status, 201, JSON.stringify(newPasswordLogin.data));
  const revokedRefresh = await jsonRequest(`${API}/auth/refresh`, {
    method: 'POST',
    body: { refreshToken: rotated.data.refreshToken },
  });
  assert.equal(revokedRefresh.response.status, 401, 'password reset must revoke existing refresh sessions');
  console.log('PASS: password reset email, OTP consumption, new password login, and session revocation');

  // Nine registration requests were made above; one more reaches the ten-request IP limit.
  // The eleventh request must be throttled.
  for (let index = 0; index < 1; index += 1) {
    const allowed = await jsonRequest(`${API}/auth/register`, {
      method: 'POST',
      body: {
        email: `winna.rate-limit.${suffix}-${index}@example.test`,
        password,
        dateOfBirth,
        termsAccepted: true,
        privacyAccepted: true,
        displayName: 'WINNA Rate Limit',
        username: `limit_${suffix.replace(/[^a-z0-9]/gi, '').slice(-12)}_${index}`,
      },
    });
    assert.equal(allowed.response.status, 201, JSON.stringify(allowed.data));
  }
  const throttled = await jsonRequest(`${API}/auth/register`, {
    method: 'POST',
    body: {
      email: `winna.rate-limit.blocked.${suffix}@example.test`,
      password,
      dateOfBirth,
      termsAccepted: true,
      privacyAccepted: true,
      displayName: 'WINNA Rate Limit Blocked',
      username: `blocked_${suffix.replace(/[^a-z0-9]/gi, '').slice(-16)}`,
    },
  });
  assert.equal(throttled.response.status, 429, JSON.stringify(throttled.data));
  assert.equal(throttled.data?.retryAfterSeconds > 0, true);
  console.log('PASS: eleventh registration attempt from the same source IP is rate-limited');

  console.log('WINNA REAL API INTEGRATION: ALL CHECKS PASSED');
}

main().catch((error) => {
  console.error('WINNA REAL API INTEGRATION FAILED');
  console.error(error);
  process.exitCode = 1;
}).finally(async () => {
  await prisma.$disconnect();
});
