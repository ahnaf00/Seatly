// Read a booking with the token saved in this tab, and resolve its seat into a readable label.
import { computed, ref, watch } from 'vue'
import { getBooking } from '@/api/bookings.api.js'
import { getSeats } from '@/api/events.api.js'
import { ApiError } from '@/api/errors.js'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'
import { seatLabel } from '@/utils/seatLabel.js'
import { useRequest } from './useRequest.js'

/** @import { Booking } from '@/types/booking.js' */

/**
 * @param {string} bookingId
 * @returns {{
 *   hasAccess: import('vue').ComputedRef<boolean>,
 *   booking: import('vue').ShallowRef<Booking | null>,
 *   seatName: import('vue').Ref<string>,
 *   loading: import('vue').Ref<boolean>,
 *   error: import('vue').Ref<string | null>,
 *   refresh: () => Promise<void>,
 * }} Booking state. hasAccess is false when this tab holds no valid token.
 */
export function useBooking(bookingId) {
  const token = useBookingSessionStore().tokenFor(bookingId)
  const request = useRequest((signal) => getBooking(bookingId, token ?? '', signal), {
    immediate: token !== null,
  })
  const seatName = ref('')

  // booking-service answers 404 for a wrong token, so it never reveals that a booking exists.
  const hasAccess = computed(() => {
    if (token === null) return false
    const failure = request.failure.value
    return !(failure instanceof ApiError && (failure.status === 401 || failure.status === 404))
  })

  // The booking stores only seat_id; the event's seat list turns it into "Section A · Row 3 · Seat 7".
  watch(
    () => request.data.value?.event_id,
    async (eventId) => {
      const booking = request.data.value
      if (eventId === undefined || !booking || seatName.value) return
      try {
        const seat = (await getSeats(eventId)).find((candidate) => candidate.id === booking.seat_id)
        seatName.value = seat ? seatLabel(seat) : `Seat ID ${booking.seat_id}`
      } catch {
        seatName.value = `Seat ID ${booking.seat_id}`
      }
    },
  )

  return {
    hasAccess,
    booking: request.data,
    seatName,
    loading: request.loading,
    error: request.error,
    refresh: request.refresh,
  }
}
