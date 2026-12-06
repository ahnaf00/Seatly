// Idempotent payment (FR-WEB-05). One key per booking; every retry, double-click or refresh
// sends the same key and the same card, so the customer can never be charged twice.
import { computed, onScopeDispose, ref } from 'vue'
import { checkout } from '@/api/bookings.api.js'
import { ApiError } from '@/api/errors.js'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'

/** @import { Booking, CardToken } from '@/types/booking.js' */

export const MAX_CHECKOUT_ATTEMPTS = 5
export const CHECKOUT_BACKOFF_MS = [1_000, 2_000, 4_000, 4_000]

/** @typedef {'idle' | 'confirmed' | 'declined' | 'expired' | 'error'} CheckoutOutcome */

/**
 * Resolve after a delay, or reject early if the signal aborts.
 * @param {number} ms
 * @param {AbortSignal} signal
 * @returns {Promise<void>} Settles when the wait ends.
 */
function wait(ms, signal) {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(resolve, ms)
    signal.addEventListener('abort', () => {
      clearTimeout(timer)
      reject(signal.reason)
    })
  })
}

/**
 * @param {string} bookingId
 * @returns {{
 *   pay: (cardToken: CardToken) => Promise<Booking | null>,
 *   paying: import('vue').Ref<boolean>,
 *   retrying: import('vue').Ref<boolean>,
 *   outcome: import('vue').Ref<CheckoutOutcome>,
 *   message: import('vue').Ref<string | null>,
 *   lockedCard: import('vue').ComputedRef<CardToken | null>,
 * }} Payment state and the pay action. retrying is true while waiting to resend after a
 *   temporary failure.
 */
export function useCheckout(bookingId) {
  const session = useBookingSessionStore()
  const paying = ref(false)
  const retrying = ref(false)
  /** @type {import('vue').Ref<CheckoutOutcome>} */
  const outcome = ref('idle')
  /** @type {import('vue').Ref<string | null>} */
  const message = ref(null)
  const lockedCard = computed(() => session.attemptFor(bookingId)?.cardToken ?? null)
  const controller = new AbortController()
  onScopeDispose(() => controller.abort())

  /**
   * @param {CardToken} cardToken Ignored if an attempt already exists for this booking.
   * @returns {Promise<Booking | null>} The confirmed booking, or null for any other outcome.
   */
  async function pay(cardToken) {
    // Guard in code, not only by disabling the button: a second click must not send a request.
    if (paying.value) return null
    const token = session.tokenFor(bookingId)
    if (token === null) return null
    paying.value = true
    message.value = null
    const attempt = session.startCheckout(bookingId, cardToken)

    try {
      for (let tries = 1; ; tries += 1) {
        try {
          const booking = await checkout(
            bookingId,
            token,
            attempt.idempotencyKey,
            attempt.cardToken,
            controller.signal,
          )
          outcome.value = 'confirmed'
          return booking
        } catch (caught) {
          if (!(caught instanceof ApiError)) throw caught
          if (caught.status === 402) {
            outcome.value = 'declined'
            message.value = 'Payment was declined. Your seat has been released.'
            return null
          }
          if (caught.status === 409 && caught.bookingStatus === 'EXPIRED') {
            outcome.value = 'expired'
            message.value = 'Your hold expired before payment finished. Please pick a seat again.'
            return null
          }
          // 503, a busy 409 (Retry-After) and network failures are safe to retry with the same key.
          const busy = caught.status === 409 && caught.retryAfterSeconds !== null
          const retryable = caught.status === 503 || caught.isNetworkError || busy
          if (!retryable || tries >= MAX_CHECKOUT_ATTEMPTS) {
            outcome.value = 'error'
            message.value = 'Payment could not be completed right now. Please try again.'
            return null
          }
          const delay = busy
            ? (caught.retryAfterSeconds ?? 1) * 1_000
            : CHECKOUT_BACKOFF_MS[Math.min(tries - 1, CHECKOUT_BACKOFF_MS.length - 1)]
          retrying.value = true
          await wait(delay, controller.signal)
          retrying.value = false
        }
      }
    } catch {
      // Only reached when the view unmounts mid-payment; the stored key resumes it later.
      return null
    } finally {
      paying.value = false
      retrying.value = false
    }
  }

  return { pay, paying, retrying, outcome, message, lockedCard }
}
