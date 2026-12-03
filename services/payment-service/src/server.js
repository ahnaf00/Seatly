import { createApp } from './app.js';
import { readConfig } from './config.js';
import { createPool } from './db.js';
import { createLogger } from './observability.js';

const config = readConfig();
const logger = createLogger(config);
const pool = createPool(config.database, () => logger.error('Idle database connection failed'));
const server = createApp({ pool, logger }).listen(config.port, '0.0.0.0');

let closing = false;
function shutdown() {
  if (closing) return;
  closing = true;
  server.close(async () => {
    try {
      await pool.end();
    } catch {
      logger.error('Database pool shutdown failed');
      process.exitCode = 1;
    }
  });
}

process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);
server.on('error', () => {
  logger.error('Management listener failed');
  process.exitCode = 1;
  shutdown();
});
