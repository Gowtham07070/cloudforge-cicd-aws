'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { createApp } = require('../app/app');

let server;
let base;

test.before(async () => {
  await new Promise((resolve) => {
    server = createApp().listen(0, '127.0.0.1', resolve);
  });
  base = `http://127.0.0.1:${server.address().port}`;
});

test.after(() => server.close());

test('GET /health returns ok', async () => {
  const res = await fetch(`${base}/health`);
  assert.strictEqual(res.status, 200);
  assert.deepStrictEqual(await res.json(), { status: 'ok' });
});

test('GET / reports the deployed version (used by the pipeline to verify a rollout)', async () => {
  process.env.APP_VERSION = 'abc123';
  const res = await fetch(`${base}/`);
  const body = await res.json();
  assert.strictEqual(body.service, 'cloudforge');
  assert.strictEqual(body.version, 'abc123');
});

test('GET /metrics exposes prometheus counters', async () => {
  const res = await fetch(`${base}/metrics`);
  assert.match(await res.text(), /cloudforge_http_requests_total \d+/);
});
