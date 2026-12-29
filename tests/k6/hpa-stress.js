import http from 'k6/http';
import { check } from 'k6';
import { Counter } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://host.docker.internal:8080';
const HOST_HEADER = __ENV.HOST_HEADER || 'ratelimit.localhost';

const serverErrors = new Counter('server_5xx_errors');

// Sustained high-concurrency ramp designed to push pod CPU above 60%
// and trigger HPA scale-out (2 -> 4..6 replicas).
export const options = {
  stages: [
    { duration: '20s', target: 40 },
    { duration: '60s', target: 120 },
    { duration: '40s', target: 120 },
    { duration: '20s', target: 0 },
  ],
  thresholds: {
    server_5xx_errors: ['count==0'],
  },
};

const params = {
  headers: {
    'Content-Type': 'application/json',
    Host: HOST_HEADER,
  },
};

export default function () {
  // Rotate across many keys to force JSON decoding, Redis lease churn, and CPU load.
  const bucketId = `${__VU}-${__ITER % 50}`;
  const payload = JSON.stringify({
    key: `stress:tenant:${bucketId}`,
    cost: 1,
    capacity: 1000,
    refillRate: 500,
    batchSize: 5,
    criticality: 'standard',
  });

  const res = http.post(`${BASE_URL}/v1/check`, payload, params);
  if (res.status >= 500) {
    serverErrors.add(1);
  }
  check(res, {
    'status is 200 or 429': (r) => r.status === 200 || r.status === 429,
  });
}
