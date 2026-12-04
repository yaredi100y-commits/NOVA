import http from 'k6/http';
import { check } from 'k6';
import { Counter, Rate, Trend } from 'k6/metrics';

const registrationFailures = new Counter('winna_registration_failures');
const registrationSuccess = new Rate('winna_registration_success_rate');
const registrationLatency = new Trend('winna_registration_latency', true);

export const options = {
  scenarios: {
    concurrent_registration_burst: {
      executor: 'per-vu-iterations',
      vus: Number(__ENV.VUS || 1000),
      iterations: 1,
      maxDuration: '3m',
      gracefulStop: '10s',
    },
  },
  thresholds: {
    http_req_failed: ['rate<0.01'],
    winna_registration_success_rate: ['rate>0.99'],
    winna_registration_latency: ['p(95)<5000'],
  },
};

const apiBase = (__ENV.API_BASE_URL || 'http://127.0.0.1:3000/api/v1').replace(/\/$/, '');
const runId = __ENV.RUN_ID || String(Date.now());

export default function () {
  const unique = `${runId}-${__VU}-${__ITER}`;
  const usernameSuffix = runId.replace(/[^a-zA-Z0-9]/g, '').slice(-6) || 'run001';
  const payload = JSON.stringify({
    email: `winna-load-${unique}@example.test`,
    password: __ENV.TEST_PASSWORD || 'WINNA-Load-Test-Only-2026!',
    dateOfBirth: '2000-01-01',
    termsAccepted: true,
    privacyAccepted: true,
    displayName: `WINNA Load ${__VU}`,
    username: `load_${__VU}_${__ITER}_${usernameSuffix}`.slice(0, 30),
  });

  const response = http.post(`${apiBase}/auth/register`, payload, {
    headers: { 'Content-Type': 'application/json' },
    tags: { endpoint: 'auth_register' },
    timeout: '60s',
  });

  const ok = check(response, {
    'registration returns HTTP 201': (r) => r.status === 201,
    'registration returns pending user': (r) => {
      try {
        return JSON.parse(r.body).user?.status === 'PENDING';
      } catch {
        return false;
      }
    },
  });

  registrationSuccess.add(ok);
  registrationLatency.add(response.timings.duration);
  if (!ok) registrationFailures.add(1);
}
