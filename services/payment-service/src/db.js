import pg from 'pg';

export function createPool(config, onIdleError) {
  const pool = new pg.Pool(config);
  pool.on('error', onIdleError);
  return pool;
}

export async function inTransaction(pool, work) {
  const client = await pool.connect();
  let releaseError;
  try {
    await client.query('BEGIN ISOLATION LEVEL READ COMMITTED');
    const result = await work(client);
    await client.query('COMMIT');
    return result;
  } catch (error) {
    try {
      await client.query('ROLLBACK');
    } catch (rollbackError) {
      releaseError = rollbackError;
    }
    throw error;
  } finally {
    client.release(releaseError);
  }
}
