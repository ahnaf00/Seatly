// Shape returned by event-service GET /api/events/{id}/seats. Types only.

/**
 * @typedef {'AVAILABLE' | 'HELD' | 'SOLD'} SeatAvailability
 */

/**
 * @typedef {object} Seat
 * @property {number} id
 * @property {string} section
 * @property {string} row_label
 * @property {string} seat_number
 * @property {SeatAvailability} availability
 */

export {}
