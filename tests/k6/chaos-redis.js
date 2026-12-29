import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://host.docker.internal:8080';
const HOST_HEADER = __ENV.HOST_HEADER || 'ratelimit.localhost';

const serverErrors = new Counter('server_5xx_errors');
const fallbackStandardAllowed = new Counter('fallback_standard_allowed');
const fallbackCriticalBlocked = new Counter('fallback_critical_blocked');

export const options = {
  vus: 10,
  duration: '90s',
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
  // Send distinct keys to force Tier 2 Redis lookups and trip the circuit breaker during outage.
  const isCritical = __ITER % 2 === 0;
  const key = isCritical
    ? `chaos:critical:${__VU}-${__ITER}`
    : `chaos:standard:${__VU}-${__ITER}`;

  const payload = JSON.stringify({
    key,
    cost: 1,
    capacity: 10,
    refillRate: 5,
    batchSize: 5,
    criticality: isCritical ? 'critical' : 'standard',
  });

  const res = http.post(`${BASE_URL}/v1/check`, payload, params);
  if (res.status >= 500) {
    serverErrors.add(1);
  }

  let tier = '';
  try {
    tier = res.json('tierUsed') || '';
  } catch (_) {
    tier = '';
  }

  if (tier === 'fallback') {
    if (isCritical && res.status === 429) {
      fallbackCriticalBlocked.add(1);
    } else if (!isCritical && res.status === 200) {
      fallbackStandardAllowed.add(1);
    }
  }

  check(res, {
    'no 5xx errors during Redis outage': (r) => r.status < 500,
    'critical fails closed on fallback': (r) =>
      !(isCritical && tier === 'fallback') || r.status === 429,
  });

  sleep(0.1);
}
