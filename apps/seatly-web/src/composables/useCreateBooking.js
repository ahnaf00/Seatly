// Hold the selected seat and keep the one-time access token for this tab.
import { ref } from 'vue'
import { createBooking } from '@/api/bookings.api.js'
import { ApiError, describeError } from '@/api/errors.js'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'

/** @import { NewBooking } from '@/types/booking.js' */

/**
 * @returns {{
 *   submitting: import('vue').Ref<boolean>,
 *   error: import('vue').Ref<string | null>,
 *   seatTaken: import('vue').Ref<boolean>,
 *   submit: (booking: NewBooking) => Promise<string | null>,
 * }} Submission state and the submit action.
 */
export function useCreateBooking() {
  const session = useBookingSessionStore()
  const submitting = ref(false)
  /** @type {import('vue').Ref<string | null>} */
  const error = ref(null)
  const seatTaken = ref(false)

  /**
   * @param {NewBooking} booking
   * @returns {Promise<string | null>} The new booking ID, or null when the hold failed.
   */
  async function submit(booking) {
    if (submitting.value) return null
    submitting.value = true
    error.value = null
    seatTaken.value = false
    try {
      const created = await createBooking(booking)
      session.remember(created.id, created.access_token)
      return created.id
    } catch (caught) {
      if (caught instanceof ApiError && caught.status === 409) {
        seatTaken.value = true
        error.value = 'That seat was just taken. Please pick another.'
      } else if (caught instanceof ApiError && caught.status === 503) {
        error.value = 'We could not hold that seat just now. Please try again.'
      } else {
        error.value = describeError(caught)
      }
      return null
    } finally {
      submitting.value = false
    }
  }

  return { submitting, error, seatTaken, submit }
}
