import { randomUUID } from 'node:crypto';
import pino from 'pino';
import { collectDefaultMetrics, Counter, Histogram, Registry } from 'prom-client';

export function createLogger(config, destination) {
  return pino({
    level: config.logLevel,
    base: { service: config.service, env: config.env, revision: config.revision },
    mixin: () => ({ correlation_id: null }),
    timestamp: () => `,"ts":"${new Date().toISOString()}"`,
    formatters: { level: (level) => ({ level }) },
    redact: {
      paths: [
        'card_token', '*.card_token', 'req.body.card_token', 'authorization', '*.authorization',
        '["idempotency-key"]', '*["idempotency-key"]',
        'req.headers.authorization', 'req.headers["idempotency-key"]',
      ],
      remove: true,
    },
  }, destination);
}

export function createObservability(logger) {
  const registry = new Registry();
  collectDefaultMetrics({ register: registry });
  const requests = new Counter({
    name: 'http_requests_total',
    help: 'Completed HTTP requests.',
    labelNames: ['method', 'route', 'status'],
    registers: [registry],
  });
  const duration = new Histogram({
    name: 'http_request_duration_seconds',
    help: 'HTTP request latency in seconds.',
    labelNames: ['method', 'route'],
    registers: [registry],
  });
  const payments = new Counter({
    name: 'payments_total',
    help: 'Persisted payment outcomes.',
    labelNames: ['outcome'],
    registers: [registry],
  });
  for (const outcome of ['APPROVED', 'DECLINED', 'VOIDED']) payments.inc({ outcome }, 0);

  function observeRequest(req, res, next) {
    const incoming = req.get('X-Correlation-Id');
    const correlation_id = /^[A-Za-z0-9][A-Za-z0-9._:-]{0,127}$/.test(incoming ?? '')
      ? incoming
      : randomUUID();
    res.set('X-Correlation-Id', correlation_id);
    const start = performance.now();
    const observe = (status) => {
      const duration_ms = performance.now() - start;
      const route = req.route?.path ?? 'unmatched';
      const method = req.method;
      requests.inc({ method, route, status });
      duration.observe({ method, route }, duration_ms / 1000);
      const level = status >= 500 ? 'error' : 'info';
      logger[level]({ correlation_id, method, route, status, duration_ms }, 'Request completed');
    };
    const onClose = () => observe(499);
    res.once('close', onClose);
    res.once('finish', () => {
      res.off('close', onClose);
      observe(res.statusCode);
    });
    next();
  }

  return { registry, payments, observeRequest };
}
