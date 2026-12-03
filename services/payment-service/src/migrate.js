import { readdir, readFile } from 'node:fs/promises';
import { pathToFileURL } from 'node:url';
import { readConfig } from './config.js';
import { createPool, inTransaction } from './db.js';
import { createLogger } from './observability.js';

const migrationsDir = new URL('../migrations/', import.meta.url);

export async function migrate(pool) {
  const files = (await readdir(migrationsDir)).filter((name) => name.endsWith('.sql')).sort();
  await inTransaction(pool, async (client) => {
    await client.query('SELECT pg_advisory_xact_lock(659612, 3)');
    await client.query(`
      CREATE TABLE IF NOT EXISTS schema_migrations (
        name text PRIMARY KEY,
        applied_at timestamptz NOT NULL DEFAULT now()
      )
    `);
    const { rows } = await client.query('SELECT name FROM schema_migrations');
    const applied = new Set(rows.map(({ name }) => name));
    for (const name of files) {
      if (applied.has(name)) continue;
      await client.query(await readFile(new URL(name, migrationsDir), 'utf8'));
      await client.query('INSERT INTO schema_migrations (name) VALUES ($1)', [name]);
    }
  });
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const config = readConfig();
  const logger = createLogger(config);
  const pool = createPool(config.database, () => logger.error('Idle database connection failed'));
  try {
    await migrate(pool);
  } catch {
    logger.error('Database migration failed');
    process.exitCode = 1;
  } finally {
    await pool.end();
  }
}
