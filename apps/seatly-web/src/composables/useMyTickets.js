// My Tickets (FR-WEB-09): every booking saved in this tab's sessionStorage, re-read live with its
// own access token, newest first, with the seat resolved to a readable label.
import { computed, onScopeDispose, ref, shallowRef } from 'vue'
import { getBooking } from '@/api/bookings.api.js'
import { getSeats } from '@/api/events.api.js'
import { ApiError } from '@/api/errors.js'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'
import { seatLabel } from '@/utils/seatLabel.js'

/** @import { Booking } from '@/types/booking.js' */

/**
 * @typedef {object} TicketEntry
 * @property {string} id Booking ID.
 * @property {Booking | null} booking Live state, or null when it could not be read.
 * @property {string} seat Readable seat label, or an empty string while unknown.
 * @property {'ok' | 'gone' | 'error'} state gone: the booking no longer accepts this tab's token.
 */

/**
 * @returns {{
 *   entries: import('vue').ShallowRef<TicketEntry[]>,
 *   loading: import('vue').Ref<boolean>,
 *   count: import('vue').ComputedRef<number>,
 *   refresh: () => Promise<void>,
 * }} Live list of this tab's bookings.
 */
export function useMyTickets() {
  const session = useBookingSessionStore()
  /** @type {import('vue').ShallowRef<TicketEntry[]>} */
  const entries = shallowRef([])
  const loading = ref(false)
  const count = computed(() => Object.keys(session.sessions).length)
  /** @type {AbortController | null} */
  let controller = null
  onScopeDispose(() => controller?.abort())

  async function refresh() {
    controller?.abort()
    const current = new AbortController()
    controller = current
    loading.value = true
    const ids = Object.keys(session.sessions)

    /** @type {TicketEntry[]} */
    const loaded = await Promise.all(
      ids.map(async (id) => {
        try {
          const booking = await getBooking(id, session.tokenFor(id) ?? '', current.signal)
          return { id, booking, seat: '', state: /** @type {const} */ ('ok') }
        } catch (caught) {
          const gone =
            caught instanceof ApiError && (caught.status === 401 || caught.status === 404)
          return { id, booking: null, seat: '', state: gone ? 'gone' : 'error' }
        }
      }),
    )
    if (current.signal.aborted) return

    // Resolve seat labels with one seat-map read per event.
    const eventIds = [
      ...new Set(loaded.flatMap((entry) => (entry.booking ? [entry.booking.event_id] : []))),
    ]
    /** @type {Map<number, Map<number, string>>} */
    const labels = new Map()
    await Promise.all(
      eventIds.map(async (eventId) => {
        try {
          const seats = await getSeats(eventId, current.signal)
          labels.set(eventId, new Map(seats.map((seat) => [seat.id, seatLabel(seat)])))
        } catch {
          labels.set(eventId, new Map())
        }
      }),
    )
    if (current.signal.aborted) return

    entries.value = loaded
      .map((entry) =>
        entry.booking
          ? {
              ...entry,
              seat:
                labels.get(entry.booking.event_id)?.get(entry.booking.seat_id) ??
                `Seat ID ${entry.booking.seat_id}`,
            }
          : entry,
      )
      .sort(
        (a, b) =>
          Date.parse(b.booking?.created_at ?? '') - Date.parse(a.booking?.created_at ?? '') || 0,
      )
    loading.value = false
  }

  void refresh()
  return { entries, loading, count, refresh }
}
