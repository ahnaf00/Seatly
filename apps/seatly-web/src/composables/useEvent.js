// One event's details for the seat-selection page.
import { getEvent } from '@/api/events.api.js'
import { useRequest } from './useRequest.js'

/** @import { SeatlyEvent } from '@/types/event.js' */

/**
 * @param {number} eventId
 * @returns {import('./useRequest.js').RequestState<SeatlyEvent>} Event request state.
 */
export function useEvent(eventId) {
  return useRequest((signal) => getEvent(eventId, signal))
}
