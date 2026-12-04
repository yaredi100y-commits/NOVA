const http = require('node:http');

const port = Number(process.env.PORT || 8090);
const webhookToken = process.env.ALERTMANAGER_WEBHOOK_TOKEN || '';
const accessToken = process.env.WHATSAPP_ACCESS_TOKEN || '';
const phoneNumberId = process.env.WHATSAPP_PHONE_NUMBER_ID || '';
const recipient = process.env.WHATSAPP_RECIPIENT || '';
const graphVersion = process.env.WHATSAPP_GRAPH_VERSION || 'v27.0';
const templateName = process.env.WHATSAPP_ALERT_TEMPLATE || 'winna_alert_notification';
const templateLanguage = process.env.WHATSAPP_TEMPLATE_LANGUAGE || 'en_US';
const graphApiBaseUrl = process.env.WHATSAPP_GRAPH_API_BASE_URL || 'https://graph.facebook.com';
const graphApiUrl = new URL(graphApiBaseUrl);
if (process.env.NODE_ENV !== 'test' && graphApiUrl.protocol !== 'https:') {
  throw new Error('WHATSAPP_GRAPH_API_BASE_URL must use HTTPS outside tests');
}
if (graphApiUrl.username || graphApiUrl.password) {
  throw new Error('WHATSAPP_GRAPH_API_BASE_URL must not contain credentials');
}

function respond(res, status, body) {
  res.writeHead(status, { 'content-type': 'application/json' });
  res.end(JSON.stringify(body));
}

function summarize(payload) {
  const alerts = Array.isArray(payload.alerts) ? payload.alerts : [];
  return alerts.slice(0, 5).map((alert) => {
    const labels = alert.labels || {};
    const annotations = alert.annotations || {};
    const state = String(alert.status || payload.status || 'unknown').toUpperCase();
    const severity = String(labels.severity || 'info').toUpperCase();
    const name = String(labels.alertname || 'WINNA alert');
    const detail = String(annotations.summary || annotations.description || 'No description');
    return `${state} [${severity}] ${name}: ${detail}`.slice(0, 900);
  }).join('\n');
}

async function sendWhatsApp(payload) {
  if (!accessToken || !phoneNumberId || !recipient) {
    throw new Error('WhatsApp credentials are not fully configured');
  }

  const bodyText = summarize(payload) || 'WINNA monitoring notification';
  const response = await fetch(new URL(`/${graphVersion}/${encodeURIComponent(phoneNumberId)}/messages`, graphApiUrl), {
    method: 'POST',
    headers: {
      authorization: `Bearer ${accessToken}`,
      'content-type': 'application/json',
    },
    body: JSON.stringify({
      messaging_product: 'whatsapp',
      recipient_type: 'individual',
      to: recipient,
      type: 'template',
      template: {
        name: templateName,
        language: { code: templateLanguage },
        components: [{
          type: 'body',
          parameters: [{ type: 'text', text: bodyText.slice(0, 1024) }],
        }],
      },
    }),
    signal: AbortSignal.timeout(10000),
  });

  const responseText = await response.text();
  let result;
  try {
    result = JSON.parse(responseText);
  } catch {
    throw new Error(`WhatsApp API returned invalid JSON (HTTP ${response.status})`);
  }
  if (!response.ok) {
    const providerMessage = result.error?.message || `HTTP ${response.status}`;
    throw new Error(`WhatsApp API delivery failed: ${String(providerMessage).slice(0, 300)}`);
  }
  const messageId = result.messages?.[0]?.id;
  if (typeof messageId !== 'string' || !messageId.startsWith('wamid.')) {
    throw new Error('WhatsApp API response did not contain a valid message ID');
  }
  return messageId;
}

const server = http.createServer(async (req, res) => {
  if (req.method === 'GET' && req.url === '/health') {
    return respond(res, 200, { status: 'ok' });
  }
  if (req.method !== 'POST' || req.url !== '/alerts') {
    return respond(res, 404, { error: 'not_found' });
  }
  if (!webhookToken || req.headers.authorization !== `Bearer ${webhookToken}`) {
    return respond(res, 401, { error: 'unauthorized' });
  }

  try {
    let raw = '';
    for await (const chunk of req) {
      raw += chunk;
      if (raw.length > 1024 * 1024) {
        return respond(res, 413, { error: 'payload_too_large' });
      }
    }
    const payload = JSON.parse(raw);
    const providerMessageId = await sendWhatsApp(payload);
    return respond(res, 200, { status: 'accepted_by_meta', provider_message_id: providerMessageId });
  } catch (error) {
    console.error('WhatsApp alert delivery failed:', error.message);
    return respond(res, 502, { error: 'delivery_failed' });
  }
});

server.listen(port, '0.0.0.0', () => {
  console.log(`WINNA WhatsApp alert bridge listening on ${port}`);
});
