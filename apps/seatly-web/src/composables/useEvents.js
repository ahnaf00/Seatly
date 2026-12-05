// The on-sale catalogue for the home page.
import { listEvents } from '@/api/events.api.js'
import { useRequest } from './useRequest.js'

/** @import { SeatlyEvent } from '@/types/event.js' */

/**
 * @returns {import('./useRequest.js').RequestState<SeatlyEvent[]>} Catalogue request state.
 */
export function useEvents() {
  return useRequest((signal) => listEvents(signal))
}
