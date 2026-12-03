import { inTransaction } from './db.js';

export async function charge(pool, { booking_id, amount_minor, currency, card_token }, key) {
  return inTransaction(pool, async (client) => {
    const status = card_token === 'tok_decline' ? 'DECLINED' : 'APPROVED';
    const inserted = await client.query(`
      INSERT INTO payments (booking_id, idempotency_key, amount_minor, currency, card_token, status)
      VALUES ($1, $2, $3, $4, $5, $6)
      ON CONFLICT DO NOTHING
      RETURNING *
    `, [booking_id, key, amount_minor, currency, card_token, status]);

    if (inserted.rowCount === 1) {
      const payment = inserted.rows[0];
      if (status === 'APPROVED') await appendEntry(client, payment, 'CHARGE', amount_minor);
      return { payment, created: true };
    }

    // A separate statement at READ COMMITTED sees the committed winner.
    const { rows: [payment] } = await client.query(
      'SELECT * FROM payments WHERE booking_id = $1', [booking_id],
    );
    if (!payment || payment.amount_minor !== amount_minor || payment.currency !== currency || payment.card_token !== card_token) {
      return { conflict: true };
    }
    return { payment, created: false };
  });
}

export async function voidCharge(pool, id) {
  return inTransaction(pool, async (client) => {
    const { rows: [payment] } = await client.query('SELECT * FROM payments WHERE id = $1 FOR UPDATE', [id]);
    if (!payment || payment.status !== 'APPROVED') return { payment, changed: false };

    const { rows: [voided] } = await client.query(`
      UPDATE payments SET status = 'VOIDED', updated_at = clock_timestamp()
      WHERE id = $1 RETURNING *
    `, [id]);
    await appendEntry(client, voided, 'VOID', -voided.amount_minor);
    return { payment: voided, changed: true };
  });
}

async function appendEntry(client, payment, type, amount) {
  await client.query(`
    INSERT INTO ledger_entries (payment_id, entry_type, amount_minor, currency)
    VALUES ($1, $2, $3, $4)
  `, [payment.id, type, amount, payment.currency]);
}

export function paymentResponse({ id, booking_id, status, amount_minor, currency, created_at, updated_at }) {
  return { payment_id: id, booking_id, status, amount_minor, currency, created_at, updated_at };
}
