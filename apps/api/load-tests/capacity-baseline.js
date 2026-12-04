import http from 'k6/http';
import { check, sleep } from 'k6';
import { Trend } from 'k6/metrics';

const responseLatency = new Trend('winna_capacity_response_latency', true);
const profile = __ENV.PROFILE || 'smoke';
const thinkTime = Math.max(1, Number(__ENV.THINK_TIME_SECONDS || 10));
const healthPath = (__ENV.HEALTH_PATH || '/health/live').replace(/^\/+/, '');

const profiles = {
  smoke: {
    stages: [
      { duration: '1m', target: 10 },
      { duration: '2m', target: 25 },
      { duration: '1m', target: 0 },
    ],
    thresholds: { http_req_failed: ['rate<0.01'], winna_capacity_response_latency: ['p(95)<500', 'p(99)<1500'] },
  },
  staging: {
    stages: [
      { duration: '2m', target: 100 },
      { duration: '3m', target: 500 },
      { duration: '5m', target: 1000 },
      { duration: '5m', target: 2500 },
      { duration: '3m', target: 0 },
    ],
    thresholds: { http_req_failed: ['rate<0.01'], winna_capacity_response_latency: ['p(95)<750', 'p(99)<2000'] },
  },
  one_million: {
    stages: [
      { duration: '10m', target: 10000 },
      { duration: '10m', target: 50000 },
      { duration: '15m', target: 100000 },
      { duration: '15m', target: 250000 },
      { duration: '20m', target: 500000 },
      { duration: '20m', target: 1000000 },
      { duration: '10m', target: 0 },
    ],
    thresholds: { http_req_failed: ['rate<0.01'], winna_capacity_response_latency: ['p(95)<1000', 'p(99)<3000'] },
  },
};

if (!profiles[profile]) {
  throw new Error(`Unknown PROFILE "${profile}". Use smoke, staging, or one_million.`);
}
if (profile === 'one_million' && __ENV.CONFIRM_DISTRIBUTED !== 'YES') {
  throw new Error('one_million requires CONFIRM_DISTRIBUTED=YES and a distributed k6 load-generator fleet.');
}

export const options = {
  scenarios: {
    winna_capacity: {
      executor: 'ramping-vus',
      startVUs: 0,
      stages: profiles[profile].stages,
      gracefulRampDown: '30s',
      gracefulStop: '30s',
    },
  },
  thresholds: profiles[profile].thresholds,
  discardResponseBodies: true,
  noConnectionReuse: false,
};

const baseUrl = (__ENV.API_BASE_URL || 'http://127.0.0.1:8080/api/v1').replace(/\/$/, '');

export default function () {
  const response = http.get(`${baseUrl}/${healthPath}`, {
    tags: { service: 'winna-api', endpoint: healthPath },
    timeout: '10s',
  });
  responseLatency.add(response.timings.duration);
  check(response, {
    'WINNA health endpoint returns HTTP 200': (r) => r.status === 200,
  });
  sleep(thinkTime);
}
