const assert = require('node:assert/strict');
const http = require('node:http');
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

async function startBridge(extraEnv = {}) {
  const port = await freePort();
  const url = `http://127.0.0.1:${port}`;
  const processHandle = spawn(process.execPath, [path.join(__dirname, 'server.js')], {
    env: {
      ...process.env,
      NODE_ENV: 'test',
      PORT: String(port),
      ALERTMANAGER_WEBHOOK_TOKEN: token,
      WHATSAPP_ACCESS_TOKEN: '',
      WHATSAPP_PHONE_NUMBER_ID: '',
      WHATSAPP_RECIPIENT: '',
      ...extraEnv,
    },
    stdio: ['ignore', 'ignore', 'pipe'],
  });

  let stderr = '';
  processHandle.stderr.setEncoding('utf8');
  processHandle.stderr.on('data', (chunk) => { stderr += chunk; });
  processHandle.on('exit', (code) => {
    if (code !== null && code !== 0) process.stderr.write(stderr);
  });

  let ready = false;
  for (let attempt = 0; attempt < 50; attempt += 1) {
    try {
      const response = await fetch(`${url}/health`);
      if (response.ok) {
        ready = true;
        break;
      }
    } catch {}
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  assert.equal(ready, true, 'WhatsApp bridge did not become ready');
  return { processHandle, url };
}

before(async () => {
  const bridge = await startBridge();
  child = bridge.processHandle;
  baseUrl = bridge.url;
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
      alerts: [{ status: 'firing', labels: { alertname: 'WINNAApiDown', severity: 'critical' } }],
    }),
  });
  assert.equal(response.status, 502);
  assert.deepEqual(await response.json(), { error: 'delivery_failed' });
});

test('sends the approved template payload to the configured Meta Graph API endpoint', async () => {
  let received;
  const mockPort = await freePort();
  const mock = http.createServer(async (req, res) => {
    let raw = '';
    for await (const chunk of req) raw += chunk;
    received = { method: req.method, url: req.url, authorization: req.headers.authorization, body: JSON.parse(raw) };
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ messages: [{ id: 'wamid.mock-message-id' }] }));
  });
  await new Promise((resolve) => mock.listen(mockPort, '127.0.0.1', resolve));

  let configuredBridge;
  try {
    configuredBridge = await startBridge({
      WHATSAPP_ACCESS_TOKEN: 'mock-access-token',
      WHATSAPP_PHONE_NUMBER_ID: '123456789',
      WHATSAPP_RECIPIENT: '255700000000',
      WHATSAPP_GRAPH_VERSION: 'v27.0',
      WHATSAPP_ALERT_TEMPLATE: 'winna_alert_notification',
      WHATSAPP_TEMPLATE_LANGUAGE: 'en_US',
      WHATSAPP_GRAPH_API_BASE_URL: `http://127.0.0.1:${mockPort}`,
    });

    const response = await fetch(`${configuredBridge.url}/alerts`, {
      method: 'POST',
      headers: { authorization: `Bearer ${token}`, 'content-type': 'application/json' },
      body: JSON.stringify({
        status: 'firing',
        alerts: [{
          status: 'firing',
          labels: { alertname: 'WINNAApiDown', severity: 'critical' },
          annotations: { summary: 'API health check failed' },
        }],
      }),
    });

    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), { status: 'accepted_by_meta', provider_message_id: 'wamid.mock-message-id' });
    assert.equal(received.method, 'POST');
    assert.equal(received.url, '/v27.0/123456789/messages');
    assert.equal(received.authorization, 'Bearer mock-access-token');
    assert.equal(received.body.messaging_product, 'whatsapp');
    assert.equal(received.body.to, '255700000000');
    assert.equal(received.body.type, 'template');
    assert.equal(received.body.template.name, 'winna_alert_notification');
    assert.equal(received.body.template.language.code, 'en_US');
    assert.match(received.body.template.components[0].parameters[0].text, /WINNAApiDown/);
    assert.match(received.body.template.components[0].parameters[0].text, /API health check failed/);
  } finally {
    if (configuredBridge?.processHandle?.exitCode === null) configuredBridge.processHandle.kill('SIGTERM');
    await new Promise((resolve) => mock.close(resolve));
  }
});
