// Per-booking secrets for this browser tab: the access token and the checkout attempt
// (idempotency key + card). Kept in sessionStorage so a refresh never charges twice (FR-WEB-05).
import { defineStore } from 'pinia'
import { reactive } from 'vue'

/** @import { CardToken } from '@/types/booking.js' */

export const SESSION_STORAGE_KEY = 'seatly.bookings'

/**
 * @typedef {object} BookingSession
 * @property {string} accessToken
 * @property {string | null} idempotencyKey Created on the first Pay click, then never changed.
 * @property {CardToken | null} cardToken Locked together with the key.
 */

/**
 * @typedef {object} CheckoutAttempt
 * @property {string} idempotencyKey
 * @property {CardToken} cardToken
 */

/** @returns {Record<string, BookingSession>} Sessions saved earlier in this tab. */
function load() {
  try {
    const saved = JSON.parse(sessionStorage.getItem(SESSION_STORAGE_KEY) ?? '{}')
    return saved && typeof saved === 'object' ? saved : {}
  } catch {
    return {}
  }
}

export const useBookingSessionStore = defineStore('bookingSession', () => {
  /** @type {Record<string, BookingSession>} */
  const sessions = reactive(load())

  function persist() {
    sessionStorage.setItem(SESSION_STORAGE_KEY, JSON.stringify(sessions))
  }

  /**
   * Keep the one-time access token returned when the seat was held.
   * @param {string} bookingId
   * @param {string} accessToken
   */
  function remember(bookingId, accessToken) {
    sessions[bookingId] = { accessToken, idempotencyKey: null, cardToken: null }
    persist()
  }

  /**
   * @param {string} bookingId
   * @returns {string | null} The access token, or null if the booking was made in another tab.
   */
  function tokenFor(bookingId) {
    return sessions[bookingId]?.accessToken ?? null
  }

  /**
   * @param {string} bookingId
   * @returns {CheckoutAttempt | null} The locked attempt, if payment has started.
   */
  function attemptFor(bookingId) {
    const session = sessions[bookingId]
    if (!session?.idempotencyKey || !session.cardToken) return null
    return { idempotencyKey: session.idempotencyKey, cardToken: session.cardToken }
  }

  /**
   * Return the checkout attempt, creating it on the first call only. Later calls return the
   * original key and card, so every retry sends an identical request.
   * @param {string} bookingId
   * @param {CardToken} cardToken Used only when no attempt exists yet.
   * @returns {CheckoutAttempt} The attempt to send.
   */
  function startCheckout(bookingId, cardToken) {
    const session = sessions[bookingId]
    if (!session) throw new Error('No session for this booking.')
    if (!session.idempotencyKey || !session.cardToken) {
      session.idempotencyKey = crypto.randomUUID()
      session.cardToken = cardToken
      persist()
    }
    return { idempotencyKey: session.idempotencyKey, cardToken: session.cardToken }
  }

  return { sessions, remember, tokenFor, attemptFor, startCheckout }
})
