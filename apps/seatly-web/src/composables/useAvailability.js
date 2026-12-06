// Seat availability per event for the catalogue cards, read from the public seat endpoint.
// Each event is loaded at most once per page view, on demand (when its card scrolls into view
// or when the "Available" filter needs it), so the catalogue's first paint stays one request.
import { onScopeDispose, reactive } from 'vue'
import { getSeats } from '@/api/events.api.js'

/** @import { Seat } from '@/types/seat.js' */

/**
 * @typedef {object} Availability
 * @property {'loading' | 'ready' | 'error'} state
 * @property {number} total
 * @property {number} available
 */

/**
 * Count the seats a customer could select now.
 * @param {Seat[]} seats Seat list from GET /api/events/{id}/seats.
 * @returns {{ total: number, available: number }} Totals for the availability bar.
 */
export function countAvailable(seats) {
  return {
    total: seats.length,
    available: seats.filter((seat) => seat.availability === 'AVAILABLE').length,
  }
}

/**
 * @returns {{
 *   byEvent: Record<number, Availability>,
 *   ensure: (eventId: number) => void,
 * }} Reactive availability keyed by event ID, and a loader that runs once per event.
 */
export function useAvailability() {
  /** @type {Record<number, Availability>} */
  const byEvent = reactive({})
  const controller = new AbortController()
  onScopeDispose(() => controller.abort())

  /** @param {number} eventId */
  function ensure(eventId) {
    if (byEvent[eventId] && byEvent[eventId].state !== 'error') return
    byEvent[eventId] = { state: 'loading', total: 0, available: 0 }
    getSeats(eventId, controller.signal).then(
      (seats) => {
        byEvent[eventId] = { state: 'ready', ...countAvailable(seats) }
      },
      () => {
        if (!controller.signal.aborted)
          byEvent[eventId] = { state: 'error', total: 0, available: 0 }
      },
    )
  }

  return { byEvent, ensure }
}
