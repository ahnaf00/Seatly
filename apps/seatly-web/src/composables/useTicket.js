// Poll for the issued ticket once the booking is confirmed, honouring the server's Retry-After.
import { ref, shallowRef, toValue, watch } from 'vue'
import { getTicket } from '@/api/bookings.api.js'
import { ApiError, describeError } from '@/api/errors.js'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'
import { usePolling } from './usePolling.js'

/** @import { Ticket } from '@/types/ticket.js' */

export const TICKET_BACKOFF_MS = 3_000
export const MAX_TICKET_LOOKUPS = 40

/**
 * @param {string} bookingId
 * @param {import('vue').MaybeRefOrGetter<boolean>} ready True once the booking is CONFIRMED.
 * @returns {{
 *   ticket: import('vue').ShallowRef<Ticket | null>,
 *   waiting: import('vue').Ref<boolean>,
 *   error: import('vue').Ref<string | null>,
 * }} Ticket state; waiting is true while the worker is still issuing.
 */
export function useTicket(bookingId, ready) {
  const token = useBookingSessionStore().tokenFor(bookingId)
  /** @type {import('vue').ShallowRef<Ticket | null>} */
  const ticket = shallowRef(null)
  const waiting = ref(false)
  /** @type {import('vue').Ref<string | null>} */
  const error = ref(null)
  let lookups = 0

  const polling = usePolling(async (signal) => {
    if (token === null) return null
    lookups += 1
    try {
      const result = await getTicket(bookingId, token, signal)
      if (result.state === 'issued') {
        ticket.value = result.ticket
        waiting.value = false
        return null
      }
      waiting.value = true
      return lookups < MAX_TICKET_LOOKUPS ? result.retryAfterSeconds * 1_000 : giveUp()
    } catch (caught) {
      if (signal.aborted) return null
      const transient =
        caught instanceof ApiError && (caught.status === 503 || caught.isNetworkError)
      if (transient && lookups < MAX_TICKET_LOOKUPS) return TICKET_BACKOFF_MS
      waiting.value = false
      error.value = transient ? slowMessage() : describeError(caught)
      return null
    }
  })

  /** @returns {null} Stops polling after too many attempts. */
  function giveUp() {
    waiting.value = false
    error.value = slowMessage()
    return null
  }

  /** @returns {string} Message shown when issuing takes unusually long. */
  function slowMessage() {
    return 'Your ticket is taking longer than usual. Refresh the page to check again.'
  }

  watch(
    () => toValue(ready),
    (isReady) => {
      if (isReady && !ticket.value) {
        waiting.value = true
        polling.start()
      }
    },
    { immediate: true },
  )

  return { ticket, waiting, error }
}
