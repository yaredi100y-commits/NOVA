const assert = require('node:assert/strict');
const { spawn } = require('node:child_process');
const net = require('node:net');
const path = require('node:path');
const { after, before, test } = require('node:test');

const token = 'test-alertmanager-token';
let child;
let baseUrl;

async function freePort() {
  const server = net.createServer();
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  const { port } = server.address();
  await new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
  return port;
}

before(async () => {
  const port = await freePort();
  baseUrl = `http://127.0.0.1:${port}`;
  child = spawn(process.execPath, [path.join(__dirname, 'server.js')], {
    env: {
      ...process.env,
      PORT: String(port),
      ALERTMANAGER_WEBHOOK_TOKEN: token,
      WHATSAPP_ACCESS_TOKEN: '',
      WHATSAPP_PHONE_NUMBER_ID: '',
      WHATSAPP_RECIPIENT: '',
    },
    stdio: ['ignore', 'ignore', 'pipe'],
  });

  let stderr = '';
  child.stderr.setEncoding('utf8');
  child.stderr.on('data', (chunk) => { stderr += chunk; });
  child.on('exit', (code) => {
    if (code !== null && code !== 0) process.stderr.write(stderr);
  });

  let ready = false;
  for (let attempt = 0; attempt < 50; attempt += 1) {
    try {
      const response = await fetch(`${baseUrl}/health`);
      if (response.ok) {
        ready = true;
        break;
      }
    } catch {}
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  assert.equal(ready, true, 'WhatsApp bridge did not become ready');
});

after(() => {
  if (child && child.exitCode === null) child.kill('SIGTERM');
});

test('health endpoint reports readiness without exposing secrets', async () => {
  const response = await fetch(`${baseUrl}/health`);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), { status: 'ok' });
});

test('rejects alert webhook requests without the bearer token', async () => {
  const response = await fetch(`${baseUrl}/alerts`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: JSON.stringify({ alerts: [] }),
  });
  assert.equal(response.status, 401);
  assert.deepEqual(await response.json(), { error: 'unauthorized' });
});

test('rejects an incorrect bearer token', async () => {
  const response = await fetch(`${baseUrl}/alerts`, {
    method: 'POST',
    headers: { authorization: 'Bearer incorrect-token', 'content-type': 'application/json' },
    body: JSON.stringify({ alerts: [] }),
  });
  assert.equal(response.status, 401);
});

test('rejects oversized webhook payloads', async () => {
  const response = await fetch(`${baseUrl}/alerts`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({ data: 'x'.repeat(1024 * 1024) }),
  });
  assert.equal(response.status, 413);
  assert.deepEqual(await response.json(), { error: 'payload_too_large' });
});

test('does not report successful delivery when Meta credentials are missing', async () => {
  const response = await fetch(`${baseUrl}/alerts`, {
    method: 'POST',
    headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
    body: JSON.stringify({
      status: 'firing',
      alerts: [{ status: 'firing', labels: { alertname: 'NOVAApiDown', severity: 'critical' } }],
    }),
  });
  assert.equal(response.status, 502);
  assert.deepEqual(await response.json(), { error: 'delivery_failed' });
});
