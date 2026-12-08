import assert from 'node:assert/strict';
import { randomUUID } from 'node:crypto';
import { PassThrough } from 'node:stream';
import { after, before, test } from 'node:test';
import request from 'supertest';
import { createApp } from '../src/app.js';
import { readConfig } from '../src/config.js';
import { createPool } from '../src/db.js';
import { migrate } from '../src/migrate.js';
import { createLogger } from '../src/observability.js';

const config = readConfig({ ...process.env, DB_DATABASE: 'payments_test', APP_ENV: 'test', LOG_LEVEL: 'info' });
const output = new PassThrough();
let logs = '';
output.on('data', (chunk) => { logs += chunk; });
const logger = createLogger(config, output);
const pool = createPool(config.database, () => logger.error('Test database connection failed'));
const api = request(createApp({ pool, logger }));

before(() => migrate(pool));
after(() => pool.end());

function body(overrides = {}) {
  return { booking_id: randomUUID(), amount_minor: 2400, currency: 'SGD', card_token: 'tok_ok', ...overrides };
}

function charge(draft, key = `charge:${draft.booking_id}`) {
  const call = api.post('/internal/charges');
  if (key !== null) call.set('Idempotency-Key', key);
  return call.send(draft);
}

async function ledger(id) {
  const result = await pool.query(
    'SELECT entry_type, amount_minor, currency FROM ledger_entries WHERE payment_id = $1 ORDER BY id', [id],
  );
  return result.rows;
}

const chargeEntry = { entry_type: 'CHARGE', amount_minor: 2400, currency: 'SGD' };
const voidEntry = { entry_type: 'VOID', amount_minor: -2400, currency: 'SGD' };

function assertProblem(response, status) {
  assert.equal(response.status, status);
  assert.match(response.headers['content-type'], /^application\/problem\+json/);
  assert.deepEqual(Object.keys(response.body).sort(), ['detail', 'status', 'title', 'type']);
  assert.equal(response.body.status, status);
}

test('approves a valid mock charge and appends one positive ledger entry', async () => {
  const draft = body();
  const { body: payment } = await charge(draft).expect(201);
  assert.deepEqual(Object.keys(payment).sort(), [
    'amount_minor', 'booking_id', 'created_at', 'currency', 'payment_id', 'status', 'updated_at',
  ]);
  assert.equal(payment.booking_id, draft.booking_id);
  assert.equal(payment.status, 'APPROVED');
  assert.deepEqual(await ledger(payment.payment_id), [chargeEntry]);
});

test('records a decline without a ledger entry and replays it as 200', async () => {
  const draft = body({ card_token: 'tok_decline' });
  const { body: payment } = await charge(draft).expect(402);
  assert.equal(payment.status, 'DECLINED');
  assert.deepEqual(await ledger(payment.payment_id), []);
  const { body: replay } = await charge(draft).expect(200).expect('Idempotent-Replayed', 'true');
  assert.deepEqual(replay, payment);
  assertProblem(await api.post(`/internal/charges/${payment.payment_id}/void`), 409);
});

test('replays the stored payment and rejects differences in amount, currency and token', async () => {
  const draft = body();
  const { body: created } = await charge(draft).expect(201);
  const { body: replay } = await charge(draft).expect(200).expect('Idempotent-Replayed', 'true');
  assert.deepEqual(replay, created);
  for (const change of [{ amount_minor: 2401 }, { currency: 'USD' }, { card_token: 'tok_other' }]) {
    assertProblem(await charge({ ...draft, ...change }), 422);
  }
  assert.deepEqual(await ledger(created.payment_id), [chargeEntry]);
  assert.equal((await pool.query('SELECT count(*)::int AS count FROM payments WHERE booking_id = $1', [
    draft.booking_id,
  ])).rows[0].count, 1);
});

test('validates keys and rejects malformed charge bodies', async () => {
  assertProblem(await charge(body(), null), 400);
  assertProblem(await charge(body(), 'charge:wrong'), 422);
  for (const invalid of [
    { booking_id: 'wrong' }, { card_token: 'abcdef' }, { card_token: '4111111111111111' },
    { card_token: 'tok_UPPERCASE' }, { currency: 'usd' }, { currency: 'USDA' },
    { amount_minor: 1.5 }, { amount_minor: '12' }, { amount_minor: 0 }, { amount_minor: 100000001 },
  ]) {
    assertProblem(await charge(body(invalid)), 422);
  }
  const draft = body();
  const call = () => api.post('/internal/charges').set('Idempotency-Key', `charge:${draft.booking_id}`).type('json');
  assertProblem(await call().send('{'), 400);
  assertProblem(await call().send({ ...draft, extra: 'x'.repeat(17000) }), 413);
});

test('twenty concurrent charges create one payment and one ledger entry', async () => {
  const draft = body();
  const responses = await Promise.all(Array.from({ length: 20 }, () => charge(draft)));
  assert.deepEqual(responses.map((result) => result.status).sort(), [...Array(19).fill(200), 201]);
  const id = responses[0].body.payment_id;
  for (const response of responses) {
    assert.equal(response.body.payment_id, id);
    if (response.status === 200) assert.equal(response.headers['idempotent-replayed'], 'true');
  }
  assert.equal((await pool.query('SELECT count(*)::int AS count FROM payments WHERE booking_id = $1', [
    draft.booking_id,
  ])).rows[0].count, 1);
  assert.deepEqual(await ledger(id), [chargeEntry]);
});

test('voids an approved payment once and returns an identical body on retry', async () => {
  const draft = body();
  const { body: payment } = await charge(draft).expect(201);
  const path = `/internal/charges/${payment.payment_id}/void`;
  const { body: voided } = await api.post(path).expect(200);
  assert.equal(voided.status, 'VOIDED');
  assert.equal(voided.created_at, payment.created_at);
  assert.deepEqual((await api.post(path).expect(200)).body, voided);
  assert.deepEqual((await charge(draft).expect(200)).body, voided);
  assert.deepEqual(await ledger(payment.payment_id), [chargeEntry, voidEntry]);
});

test('ten concurrent voids append one negative ledger entry', async () => {
  const { body: payment } = await charge(body()).expect(201);
  const path = `/internal/charges/${payment.payment_id}/void`;
  const responses = await Promise.all(Array.from({ length: 10 }, () => api.post(path).expect(200)));
  for (const response of responses) assert.deepEqual(response.body, responses[0].body);
  assert.equal(responses[0].body.status, 'VOIDED');
  assert.deepEqual(await ledger(payment.payment_id), [chargeEntry, voidEntry]);
});

test('looks up payments by id and booking, and returns 404 for unknown or invalid ids', async () => {
  const { body: payment } = await charge(body()).expect(201);
  assert.deepEqual((await api.get(`/internal/charges/${payment.payment_id}`).expect(200)).body, payment);
  assert.deepEqual((await api.get(`/internal/charges/by-booking/${payment.booking_id}`).expect(200)).body, payment);
  for (const id of [randomUUID(), 'invalid', '%ff']) {
    assertProblem(await api.get(`/internal/charges/${id}`), 404);
    assertProblem(await api.get(`/internal/charges/by-booking/${id}`), 404);
    assertProblem(await api.post(`/internal/charges/${id}/void`), 404);
  }
});

test('PostgreSQL rejects updates, deletes and truncation of the ledger', async () => {
  const { body: payment } = await charge(body()).expect(201);
  await assert.rejects(pool.query('UPDATE ledger_entries SET amount_minor = 1 WHERE payment_id = $1',
    [payment.payment_id]), /ledger_entries is append-only/);
  await assert.rejects(pool.query('DELETE FROM ledger_entries WHERE payment_id = $1', [payment.payment_id]),
    /ledger_entries is append-only/);
  await assert.rejects(pool.query('TRUNCATE ledger_entries'), /ledger_entries is append-only/);
  assert.deepEqual(await ledger(payment.payment_id), [chargeEntry]);
});

test('reports health, readiness, metrics with route templates, and no public routes', async () => {
  await api.get('/health').expect(200);
  await api.get('/ready').expect(200);
  assertProblem(await api.get('/api/anything'), 404);
  assertProblem(await api.get('/internal/unknown'), 404);
  const { body: payment } = await charge(body()).expect(201);
  await api.get(`/internal/charges/${payment.payment_id}`).expect(200);
  const { text } = await api.get('/metrics').expect(200).expect('Content-Type', /^text\/plain/);
  for (const name of ['http_requests_total', 'http_request_duration_seconds', 'payments_total',
    'process_resident_memory_bytes']) {
    assert.ok(text.includes(name));
  }
  assert.match(text, /route="\/internal\/charges\/:id"/);
  assert.ok(!text.includes(payment.payment_id));
});

test('readiness fails when PostgreSQL is unreachable or takes too long', async () => {
  const badPool = createPool({ ...config.database, host: '127.0.0.1', port: 1 }, () => {});
  try {
    const unavailable = request(createApp({ pool: badPool, logger }));
    await unavailable.get('/health').expect(200);
    assertProblem(await unavailable.get('/ready'), 503);
  } finally {
    await badPool.end();
  }
  const slowPool = { query: () => new Promise(() => {}) };
  assertProblem(await request(createApp({ pool: slowPool, logger })).get('/ready').timeout(10000), 503);
});

test('logs one structured record per request without the token or request credentials', async () => {
  const draft = body({ card_token: 'tok_sensitive_test' });
  const start = logs.length;
  await charge(draft).set('X-Correlation-Id', 'test-request').set('Authorization', 'Bearer test-auth-marker')
    .expect(201).expect('X-Correlation-Id', 'test-request');
  const captured = logs.slice(start).trim();
  assert.equal(captured.split('\n').length, 1);
  for (const value of [draft.card_token, 'test-auth-marker', `charge:${draft.booking_id}`]) {
    assert.ok(!captured.includes(value), 'The request log contains sensitive input');
  }
  const record = JSON.parse(captured);
  assert.equal(record.correlation_id, 'test-request');
  assert.equal(record.level, 'info');
  assert.equal(record.service, config.service);
  assert.equal(record.env, 'test');
  assert.equal(record.revision, config.revision);
  assert.equal(record.method, 'POST');
  assert.equal(record.route, '/internal/charges');
  assert.equal(record.status, 201);
  assert.ok(Date.parse(record.ts));
  assert.ok(record.duration_ms >= 0);
  assert.ok(record.msg);
  const invalid = await api.get('/health').set('X-Correlation-Id', 'invalid id').expect(200);
  assert.match(invalid.headers['x-correlation-id'], /^[0-9a-f-]{36}$/);
});
