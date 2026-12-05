// Shapes returned by event-service GET /api/events and GET /api/events/{id}. Types only.

/**
 * @typedef {object} Venue
 * @property {number} id
 * @property {string} name
 * @property {string} city
 */

/**
 * Named SeatlyEvent so it never shadows the DOM's global Event type.
 * @typedef {object} SeatlyEvent
 * @property {number} id
 * @property {string} title
 * @property {string} starts_at ISO-8601 instant in UTC.
 * @property {number} price_minor Price in the currency's minor unit (cents).
 * @property {string} currency ISO 4217 code, for example "SGD".
 * @property {string} status For example "ON_SALE".
 * @property {Venue} venue
 */

export {}
