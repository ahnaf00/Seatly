export function readConfig(env = process.env) {
  return {
    port: Number(env.MANAGEMENT_PORT ?? 8081),
    service: env.SERVICE_NAME ?? 'payment-service',
    env: env.APP_ENV ?? 'local',
    revision: env.APP_REVISION ?? 'dev',
    logLevel: env.LOG_LEVEL ?? 'info',
    database: {
      host: env.DB_HOST ?? '127.0.0.1',
      port: Number(env.DB_PORT ?? 5432),
      database: env.DB_DATABASE ?? 'payments_db',
      user: env.DB_USERNAME ?? 'payments_app',
      password: env.DB_PASSWORD ?? '',
      max: 5,
      connectionTimeoutMillis: 2000,
      statement_timeout: 5000,
    },
  };
}
