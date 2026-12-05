// Calls to booking-service: create a hold, read it, pay for it, and fetch the issued ticket.
import { request } from './http.js'

/** @import { Booking, CardToken, CreatedBooking, NewBooking } from '@/types/booking.js' */
/** @import { Ticket, TicketLookup } from '@/types/ticket.js' */

const DEFAULT_TICKET_RETRY_SECONDS = 2

/**
 * Hold a seat. The returned access token is the only credential for this booking.
 * @param {NewBooking} booking
 * @param {AbortSignal} [signal]
 * @returns {Promise<CreatedBooking>} The pending booking and its one-time access token.
 */
export async function createBooking({ eventId, seatId, name, email }, signal) {
  const { data } = await request('/api/bookings', {
    method: 'POST',
    body: { event_id: eventId, seat_id: seatId, customer: { name, email } },
    signal,
  })
  return /** @type {CreatedBooking} */ (data)
}

/**
 * @param {string} bookingId
 * @param {string} token Access token from createBooking.
 * @param {AbortSignal} [signal]
 * @returns {Promise<Booking>} Current booking; an unpaid hold past expiry reads as EXPIRED.
 */
export async function getBooking(bookingId, token, signal) {
  const { data } = await request(`/api/bookings/${bookingId}`, { token, signal })
  return /** @type {Booking} */ (data)
}

/**
 * Pay for a held seat. Callers must reuse the same key and card on every retry.
 * @param {string} bookingId
 * @param {string} token
 * @param {string} idempotencyKey One key per booking checkout.
 * @param {CardToken} cardToken
 * @param {AbortSignal} [signal]
 * @returns {Promise<Booking>} The confirmed booking.
 */
export async function checkout(bookingId, token, idempotencyKey, cardToken, signal) {
  const { data } = await request(`/api/bookings/${bookingId}/checkout`, {
    method: 'POST',
    token,
    headers: { 'Idempotency-Key': idempotencyKey },
    body: { card_token: cardToken },
    signal,
  })
  return /** @type {Booking} */ (data)
}

/**
 * Look up the ticket. A 202 means the worker is still issuing it.
 * @param {string} bookingId
 * @param {string} token
 * @param {AbortSignal} [signal]
 * @returns {Promise<TicketLookup>} The ticket, or how long to wait before asking again.
 */
export async function getTicket(bookingId, token, signal) {
  const { status, data, retryAfterSeconds } = await request(`/api/bookings/${bookingId}/ticket`, {
    token,
    signal,
  })
  if (status === 202) {
    return {
      state: 'issuing',
      retryAfterSeconds: retryAfterSeconds ?? DEFAULT_TICKET_RETRY_SECONDS,
    }
  }
  return { state: 'issued', ticket: /** @type {Ticket} */ (data) }
}
