-- Run in bookings_db after restore.sh stages read-only copies from events_db,
-- payments_db and the restored Redis ticket hashes in session-local tables.
BEGIN READ ONLY;

SELECT 'bookings_total=' || count(*) FROM bookings;
SELECT 'bookings_confirmed=' || count(*) FROM bookings WHERE status = 'CONFIRMED';
SELECT 'confirmed_amount_minor=' || coalesce(sum(amount_minor), 0)
FROM bookings WHERE status = 'CONFIRMED';
SELECT 'payments=' || count(*) FROM payments;
SELECT 'ledger_entries=' || count(*) FROM ledger_entries;
SELECT 'events=' || count(*) FROM events;
SELECT 'seats=' || count(*) FROM seats;
SELECT 'seat_holds=' || count(*) FROM seat_holds;
SELECT 'tickets=' || count(*) FROM tickets;
SELECT 'outbox_events=' || count(*) FROM outbox_events;
SELECT 'last_confirmation_outbox_id=' || coalesce(max(id)::text, 'none')
FROM outbox_events WHERE type = 'booking.confirmed';

SELECT format('confirmed_%s_minor=%s', currency, sum(amount_minor))
FROM bookings WHERE status = 'CONFIRMED' GROUP BY currency ORDER BY currency;
SELECT format('approved_%s_minor=%s', currency, sum(amount_minor))
FROM payments WHERE status = 'APPROVED' GROUP BY currency ORDER BY currency;
SELECT format('ledger_net_%s_minor=%s', currency, sum(amount_minor))
FROM ledger_entries GROUP BY currency ORDER BY currency;

-- Check references in both directions, including records outside the latest booking.
SELECT 'invalid_payment_booking=' || count(*)
FROM payments p LEFT JOIN bookings b ON b.id = p.booking_id AND b.payment_id = p.id
WHERE b.id IS NULL;
SELECT 'invalid_booking_payment=' || count(*)
FROM bookings b LEFT JOIN payments p ON p.id = b.payment_id AND p.booking_id = b.id
WHERE (b.payment_id IS NOT NULL OR b.payment_status IS NOT NULL OR b.status = 'CONFIRMED')
  AND (p.id IS NULL OR p.status IS DISTINCT FROM b.payment_status
       OR p.amount_minor <> b.amount_minor OR p.currency <> b.currency
       OR (p.status = 'APPROVED') <> (b.status = 'CONFIRMED'));
SELECT 'invalid_ledger_payment=' || count(*)
FROM ledger_entries l LEFT JOIN payments p ON p.id = l.payment_id
WHERE p.id IS NULL OR l.currency <> p.currency;
SELECT 'invalid_ledger_balance=' || count(*)
FROM payments p LEFT JOIN (
  SELECT payment_id, sum(amount_minor) AS net FROM ledger_entries GROUP BY payment_id
) l ON l.payment_id = p.id
WHERE coalesce(l.net, 0) <> CASE WHEN p.status = 'APPROVED' THEN p.amount_minor ELSE 0 END;
SELECT 'invalid_hold_booking=' || count(*)
FROM seat_holds h LEFT JOIN bookings b ON b.id = h.booking_id AND b.hold_id = h.id
WHERE b.id IS NULL;
SELECT 'invalid_booking_seat=' || count(*)
FROM bookings b
LEFT JOIN seat_holds h ON h.id = b.hold_id AND h.booking_id = b.id
                      AND h.seat_id = b.seat_id AND h.event_id = b.event_id
LEFT JOIN events e ON e.id = b.event_id
LEFT JOIN seats s ON s.id = b.seat_id AND s.venue_id = e.venue_id
WHERE h.id IS NULL OR s.id IS NULL OR (h.status = 'SOLD') <> (b.status = 'CONFIRMED');
SELECT 'invalid_ticket_booking=' || count(*)
FROM tickets t LEFT JOIN bookings b ON b.id = t.booking_id AND b.status = 'CONFIRMED'
WHERE b.id IS NULL;
SELECT 'invalid_missing_ticket=' || count(*)
FROM bookings b LEFT JOIN tickets t ON t.booking_id = b.id
WHERE b.status = 'CONFIRMED' AND t.booking_id IS NULL;
SELECT 'invalid_missing_confirmation=' || count(*)
FROM bookings b LEFT JOIN outbox_events o ON o.booking_id = b.id AND o.type = 'booking.confirmed'
WHERE b.status = 'CONFIRMED' AND o.id IS NULL;

WITH latest AS (
  SELECT b.id, b.confirmed_at, p.id AS payment_id, h.id AS hold_id,
         e.id AS event_id, s.id AS seat_id, t.ticket_ref, o.message_id
  FROM bookings b
  JOIN payments p ON p.booking_id = b.id AND p.id = b.payment_id
                 AND p.amount_minor = b.amount_minor AND p.currency = b.currency
  JOIN seat_holds h ON h.booking_id = b.id AND h.id = b.hold_id AND h.status = 'SOLD'
  JOIN events e ON e.id = h.event_id AND e.id = b.event_id
  JOIN seats s ON s.id = h.seat_id AND s.id = b.seat_id AND s.venue_id = e.venue_id
  JOIN tickets t ON t.booking_id = b.id
  JOIN outbox_events o ON o.booking_id = b.id AND o.type = 'booking.confirmed'
  WHERE b.status = 'CONFIRMED' AND b.confirmed_at IS NOT NULL
    AND b.payment_status = 'APPROVED' AND p.status = 'APPROVED'
  ORDER BY b.confirmed_at DESC NULLS LAST, b.id DESC LIMIT 1
)
SELECT unnest(ARRAY[
  'latest_confirmed_booking_id=' || id,
  'latest_confirmed_at=' || to_char(confirmed_at AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS.US"Z"'),
  'latest_payment_id=' || payment_id,
  'latest_hold_id=' || hold_id,
  'latest_event_id=' || event_id,
  'latest_seat_id=' || seat_id,
  'latest_ticket_ref=' || ticket_ref,
  'latest_confirmation_message_id=' || message_id
]) FROM latest;
COMMIT;
