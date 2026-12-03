import express from 'express';
import { STATUS_CODES } from 'node:http';
import { createObservability } from './observability.js';
import { charge, paymentResponse, voidCharge } from './payments.js';

const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const token = /^tok_[a-z0-9_]{1,60}$/;
const currencyCode = /^[A-Z]{3}$/;

function problem(res, status, detail) {
  return res.status(status).type('application/problem+json').json({
    type: 'about:blank',
    title: STATUS_CODES[status],
    status,
    detail,
  });
}

function notFound(res) {
  return problem(res, 404, 'The requested resource could not be found.');
}

export function createApp({ pool, logger }) {
  const app = express();
  app.disable('x-powered-by');
  app.enable('case sensitive routing');
  app.enable('strict routing');
  const { registry, payments, observeRequest } = createObservability(logger);
  app.use(observeRequest);

  app.get('/health', (_req, res) => res.json({ status: 'ok' }));
  app.get('/ready', async (_req, res) => {
    let timer;
    try {
      const deadline = new Promise((_, reject) => {
        timer = setTimeout(() => reject(new Error('Readiness deadline exceeded')), 1000);
      });
      await Promise.race([pool.query({ text: 'SELECT 1', query_timeout: 1000 }), deadline]);
      res.json({ status: 'ok' });
    } catch {
      problem(res, 503, 'The database is unavailable.');
    } finally {
      clearTimeout(timer);
    }
  });
  app.get('/metrics', async (_req, res) => {
    res.set('Content-Type', registry.contentType).send(await registry.metrics());
  });

  app.post('/internal/charges', (req, res, next) => {
    if (!req.get('Idempotency-Key')) return problem(res, 400, 'Idempotency-Key is required.');
    next();
  }, express.json({ limit: '16kb' }), async (req, res) => {
    const { booking_id, amount_minor, currency, card_token } = req.body ?? {};
    if (typeof booking_id !== 'string' || !uuid.test(booking_id)) {
      return problem(res, 422, 'booking_id must be a UUID.');
    }
    const key = req.get('Idempotency-Key');
    if (key !== `charge:${booking_id}`) {
      return problem(res, 422, 'Idempotency-Key must match charge:{booking_id}.');
    }
    if (!Number.isInteger(amount_minor) || amount_minor < 1 || amount_minor > 100000000) {
      return problem(res, 422, 'amount_minor must be an integer between 1 and 100000000.');
    }
    if (typeof currency !== 'string' || !currencyCode.test(currency)) {
      return problem(res, 422, 'currency must be three uppercase letters.');
    }
    if (typeof card_token !== 'string' || !token.test(card_token)) {
      return problem(res, 422, 'card_token must be a valid mock token.');
    }

    const result = await charge(pool, { booking_id, amount_minor, currency, card_token }, key);
    if (result.conflict) return problem(res, 422, 'The charge differs from the stored payment.');
    const { payment, created } = result;
    if (!created) {
      return res.set('Idempotent-Replayed', 'true').json(paymentResponse(payment));
    }
    payments.inc({ outcome: payment.status });
    return res.status(payment.status === 'APPROVED' ? 201 : 402).json(paymentResponse(payment));
  });

  app.post('/internal/charges/:id/void', async (req, res) => {
    if (!uuid.test(req.params.id)) return notFound(res);
    const { payment, changed } = await voidCharge(pool, req.params.id);
    if (!payment) return notFound(res);
    if (payment.status === 'DECLINED') return problem(res, 409, 'A declined charge cannot be voided.');
    if (changed) payments.inc({ outcome: 'VOIDED' });
    return res.json(paymentResponse(payment));
  });

  app.get('/internal/charges/by-booking/:booking_id', async (req, res) => {
    const id = req.params.booking_id;
    if (!uuid.test(id)) return notFound(res);
    const { rows: [payment] } = await pool.query('SELECT * FROM payments WHERE booking_id = $1', [id]);
    return payment ? res.json(paymentResponse(payment)) : notFound(res);
  });
  app.get('/internal/charges/:id', async (req, res) => {
    const id = req.params.id;
    if (!uuid.test(id)) return notFound(res);
    const { rows: [payment] } = await pool.query('SELECT * FROM payments WHERE id = $1', [id]);
    return payment ? res.json(paymentResponse(payment)) : notFound(res);
  });

  app.use((_req, res) => notFound(res));
  app.use((error, _req, res, _next) => {
    if (res.headersSent) return res.destroy();
    if (error instanceof URIError) return notFound(res);
    if (error.type === 'entity.too.large') return problem(res, 413, 'The request body exceeds 16 KB.');
    if ([400, 415].includes(error.status)) {
      return problem(res, error.status, 'The request body could not be read as JSON.');
    }
    return problem(res, 500, 'An unexpected error occurred.');
  });
  return app;
}
