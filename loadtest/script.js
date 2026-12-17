import http from 'k6/http';
import { check, sleep } from 'k6';
import { Counter, Rate } from 'k6/metrics';

const BASE_URL = __ENV.BASE_URL || 'http://localhost:3000';
const TARGET_VUS = Number(__ENV.VUS || 50);

const cacheHits = new Counter('cache_hits');
const cacheMisses = new Counter('cache_misses');
const cacheBypasses = new Counter('cache_bypasses');
const cacheHitRate = new Rate('cache_hit_rate');

export const options = {
  stages: [
    { duration: __ENV.RAMP_UP || '3m', target: TARGET_VUS },
    { duration: __ENV.STEADY || '5m', target: TARGET_VUS },
    { duration: __ENV.RAMP_DOWN || '2m', target: 0 },
  ],
  summaryTrendStats: ['avg', 'min', 'med', 'p(90)', 'p(95)', 'p(99)', 'max'],
  thresholds: {
    http_req_failed: ['rate<0.05'],
  },
};

export function setup() {
  http.post(`${BASE_URL}/api/cache/reset`);
  const usersRes = http.get(`${BASE_URL}/api/users`);
  let authorIds = [1];
  if (usersRes.status === 200) {
    const users = (usersRes.json() && usersRes.json().users) || [];
    if (users.length > 0) {
      authorIds = users.map((u) => u.id);
    }
  }
  const statsRes = http.get(`${BASE_URL}/api/cache/stats`);
  let startStats = null;
  if (statsRes.status === 200) {
    startStats = statsRes.json();
  }
  return { startStats, authorIds };
}

export default function (data) {
  const authorIds = (data && data.authorIds) || [1];
  const authorId = authorIds[(__VU + __ITER) % authorIds.length];
  const payload = JSON.stringify({
    author_id: authorId,
    title: `Load test post vu=${__VU} iter=${__ITER}`,
    content: 'Automated load test payload for cloud scaling and caching benchmark.',
  });

  const createRes = http.post(`${BASE_URL}/api/posts`, payload, {
    headers: { 'Content-Type': 'application/json' },
    tags: { endpoint: 'POST /api/posts' },
  });

  check(createRes, {
    'POST /api/posts status is 201': (r) => r.status === 201,
  });

  let createdPostId = 1;
  if (createRes.status === 201) {
    const body = createRes.json();
    if (body && body.post && body.post.id) {
      createdPostId = body.post.id;
    }
  }

  for (let i = 0; i < 5; i++) {
    const listRes = http.get(`${BASE_URL}/api/posts`, {
      tags: { endpoint: 'GET /api/posts' },
    });
    check(listRes, {
      'GET /api/posts status is 200': (r) => r.status === 200,
    });
    const xCache = listRes.headers['X-Cache'] || listRes.headers['x-cache'];
    if (xCache === 'HIT') {
      cacheHits.add(1);
      cacheHitRate.add(1);
    } else if (xCache === 'MISS') {
      cacheMisses.add(1);
      cacheHitRate.add(0);
    } else {
      cacheBypasses.add(1);
    }
  }

  for (let i = 0; i < 2; i++) {
    const postRes = http.get(`${BASE_URL}/api/posts/${createdPostId}`, {
      tags: { endpoint: 'GET /api/posts/:id' },
    });
    check(postRes, {
      'GET /api/posts/:id status is 200': (r) => r.status === 200,
    });
  }

  for (let i = 0; i < 2; i++) {
    const authorRes = http.get(`${BASE_URL}/api/users/${authorId}`, {
      tags: { endpoint: 'GET /api/users/:id' },
    });
    check(authorRes, {
      'GET /api/users/:id status is 200': (r) => r.status === 200,
    });
  }

  sleep(0.1);
}

export function teardown(data) {
  const endRes = http.get(`${BASE_URL}/api/cache/stats`);
  if (endRes.status === 200 && data && data.startStats) {
    const endStats = endRes.json();
    const startPg = data.startStats.pg_stat_database || {};
    const endPg = endStats.pg_stat_database || {};
    const xactDelta =
      Number(endPg.xact_commit || 0) - Number(startPg.xact_commit || 0);
    const tupDelta =
      Number(endPg.tup_fetched || 0) - Number(startPg.tup_fetched || 0);
    console.log(
      `DB delta during run: xact_commit=${xactDelta}, tup_fetched=${tupDelta}, cache_enabled=${endStats.cache_enabled}`
    );
  }
}
