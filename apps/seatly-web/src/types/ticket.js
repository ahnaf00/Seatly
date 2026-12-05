// Shape returned by booking-service GET /api/bookings/{id}/ticket. Types only.

/**
 * @typedef {object} Ticket
 * @property {string} booking_id
 * @property {string} ticket_ref For example "TKT-ABCDEFGHIJKLMNOPQRST".
 * @property {string} qr_svg SVG markup. Render only as an image, never as HTML.
 * @property {string} issued_at ISO-8601 instant.
 */

/**
 * Result of one ticket lookup: either the ticket, or "still issuing, ask again later".
 * @typedef {{ state: 'issued', ticket: Ticket } | { state: 'issuing', retryAfterSeconds: number }} TicketLookup
 */

export {}
