// Shapes returned by the admin APIs (/api/admin/*, FR-ADM-02…06). Types only.

/**
 * @typedef {object} SeatCounts
 * @property {number} total
 * @property {number} available
 * @property {number} held
 * @property {number} sold
 */

/**
 * GET /api/admin/events item: the public event shape plus seat counts, in any status.
 * @typedef {import('./event.js').SeatlyEvent & { seat_counts: SeatCounts }} AdminEvent
 */

/**
 * @typedef {object} AdminVenue
 * @property {number} id
 * @property {string} name
 * @property {string} city
 * @property {number} seat_count
 */

/**
 * @typedef {object} NewSection
 * @property {string} label
 * @property {number} rows
 * @property {number} seats_per_row
 */

/**
 * POST /api/admin/events body: either venue_id or venue.
 * @typedef {object} NewEvent
 * @property {string} title
 * @property {string} starts_at ISO-8601 instant with an offset.
 * @property {number} price_minor
 * @property {string} currency
 * @property {'DRAFT' | 'ON_SALE'} status
 * @property {number} [venue_id]
 * @property {{ name: string, city: string, sections: NewSection[] }} [venue]
 */

/**
 * GET /api/admin/bookings item. Never contains the customer's name or raw email.
 * @typedef {object} AdminBooking
 * @property {string} id
 * @property {number} event_id
 * @property {string} event_title
 * @property {number} seat_id
 * @property {number} amount_minor
 * @property {string} currency
 * @property {import('./booking.js').BookingStatus} status
 * @property {'APPROVED' | 'DECLINED' | 'VOIDED' | null} payment_status
 * @property {string} hold_expires_at
 * @property {string} created_at
 * @property {string | null} confirmed_at
 * @property {string} customer_email_masked
 */

/**
 * @typedef {object} OutboxState
 * @property {string | null} published_at
 * @property {number} attempts
 * @property {string | null} correlation_id Null when none was recorded.
 */

/**
 * GET /api/admin/bookings/{id}.
 * @typedef {AdminBooking & { updated_at: string, outbox: OutboxState | null }} AdminBookingDetail
 */

/**
 * @typedef {object} BookingPage
 * @property {AdminBooking[]} data
 * @property {{ page: number, per_page: number, total: number }} meta
 */

/**
 * GET /api/admin/bookings/summary. Money stays in integer minor units per currency.
 * @typedef {object} BookingSummary
 * @property {Record<import('./booking.js').BookingStatus, number>} counts
 * @property {{ currency: string, amount_minor: number }[]} confirmed_sales
 * @property {number} total
 */

/**
 * @typedef {object} BookingQuery
 * @property {import('./booking.js').BookingStatus} [status]
 * @property {number} [eventId]
 * @property {number} [page]
 * @property {number} [perPage]
 */

export {}
