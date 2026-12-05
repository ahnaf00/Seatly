// Read-only calls to event-service: the catalogue, one event, and its seat availability.
import { request } from './http.js'

/** @import { SeatlyEvent } from '@/types/event.js' */
/** @import { Seat } from '@/types/seat.js' */

/**
 * @param {AbortSignal} [signal]
 * @returns {Promise<SeatlyEvent[]>} On-sale events, earliest first.
 */
export async function listEvents(signal) {
  const { data } = await request('/api/events', { signal })
  return /** @type {SeatlyEvent[]} */ (data)
}

/**
 * @param {number} eventId
 * @param {AbortSignal} [signal]
 * @returns {Promise<SeatlyEvent>} The event with its venue.
 */
export async function getEvent(eventId, signal) {
  const { data } = await request(`/api/events/${eventId}`, { signal })
  return /** @type {SeatlyEvent} */ (data)
}

/**
 * @param {number} eventId
 * @param {AbortSignal} [signal]
 * @returns {Promise<Seat[]>} Every seat with its current availability.
 */
export async function getSeats(eventId, signal) {
  const { data } = await request(`/api/events/${eventId}/seats`, { signal })
  return /** @type {Seat[]} */ (data)
}
