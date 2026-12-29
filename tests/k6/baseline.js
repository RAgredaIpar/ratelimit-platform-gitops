import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://host.docker.internal:8080';
const HOST_HEADER = __ENV.HOST_HEADER || 'ratelimit.localhost';

const serverErrors = new Counter('server_5xx_errors');

export const options = {
  stages: [
    { duration: '15s', target: 15 },
    { duration: '30s', target: 25 },
    { duration: '15s', target: 0 },
  ],
  thresholds: {
    http_req_duration: ['p(95)<50', 'p(99)<120'],
    server_5xx_errors: ['count==0'],
    checks: ['rate>0.99'],
  },
};

const params = {
  headers: {
    'Content-Type': 'application/json',
    Host: HOST_HEADER,
  },
};

export default function () {
  const isCritical = Math.random() < 0.2;
  const key = isCritical
    ? `critical:checkout:${__VU % 5}`
    : `standard:api:${__VU % 20}`;

  const payload = JSON.stringify({
    key,
    cost: 1,
    capacity: isCritical ? 200 : 100,
    refillRate: isCritical ? 100 : 60,
    batchSize: 20,
    criticality: isCritical ? 'critical' : 'standard',
  });

  const res = http.post(`${BASE_URL}/v1/check`, payload, params);
  if (res.status >= 500) {
    serverErrors.add(1);
  }

  check(res, {
    'status is 200 or 429': (r) => r.status === 200 || r.status === 429,
    'no 5xx errors': (r) => r.status < 500,
  });

  sleep(0.05);
}
