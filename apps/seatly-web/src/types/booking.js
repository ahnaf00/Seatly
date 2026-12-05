// Shapes exchanged with booking-service /api/bookings. Types only.

/**
 * @typedef {'PENDING' | 'CONFIRMED' | 'FAILED' | 'EXPIRED'} BookingStatus
 */

/**
 * The two mock payment outcomes the payment service understands.
 * @typedef {'tok_visa' | 'tok_decline'} CardToken
 */

/**
 * A booking as returned by GET /api/bookings/{id} and a successful checkout.
 * @typedef {object} Booking
 * @property {string} id UUID.
 * @property {number} event_id
 * @property {number} seat_id
 * @property {BookingStatus} status
 * @property {string | null} payment_status
 * @property {string} hold_expires_at ISO-8601 instant.
 * @property {number} amount_minor
 * @property {string} currency
 * @property {string} event_title
 * @property {string} event_starts_at ISO-8601 instant.
 * @property {string | null} confirmed_at ISO-8601 instant once confirmed.
 * @property {string} [created_at] ISO-8601 instant; used to size the hold countdown.
 */

/**
 * The 201 response to POST /api/bookings. The access token is shown only this once.
 * @typedef {object} CreatedBooking
 * @property {string} id
 * @property {BookingStatus} status
 * @property {string} hold_expires_at
 * @property {number} amount_minor
 * @property {string} currency
 * @property {string} event_title
 * @property {string} event_starts_at
 * @property {string} access_token
 */

/**
 * @typedef {object} NewBooking
 * @property {number} eventId
 * @property {number} seatId
 * @property {string} name
 * @property {string} email
 */

export {}
