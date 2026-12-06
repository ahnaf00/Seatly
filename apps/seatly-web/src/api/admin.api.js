// Calls to the token-protected admin APIs (FR-ADM-02…06). Every call sends the admin token as
// a Bearer credential; it never appears in a URL. The token is passed in by the caller.
import { request } from './http.js'

/** @import { AdminBookingDetail, AdminEvent, AdminVenue, BookingPage, BookingQuery, BookingSummary, NewEvent } from '@/types/admin.js' */
/** @import { Seat } from '@/types/seat.js' */

/**
 * @param {string} token Admin token.
 * @param {AbortSignal} [signal]
 * @returns {Promise<AdminEvent[]>} Every event in any status, earliest first, with seat counts.
 */
export async function listAdminEvents(token, signal) {
  const { data } = await request('/api/admin/events', { token, signal })
  return /** @type {AdminEvent[]} */ (data)
}

/**
 * @param {number} eventId
 * @param {string} token
 * @param {AbortSignal} [signal]
 * @returns {Promise<Seat[]>} Seat availability for any event, including drafts.
 */
export async function getAdminSeats(eventId, token, signal) {
  const { data } = await request(`/api/admin/events/${eventId}/seats`, { token, signal })
  return /** @type {Seat[]} */ (data)
}

/**
 * @param {string} token
 * @param {AbortSignal} [signal]
 * @returns {Promise<AdminVenue[]>} Venues with their seat counts.
 */
export async function listVenues(token, signal) {
  const { data } = await request('/api/admin/venues', { token, signal })
  return /** @type {AdminVenue[]} */ (data)
}

/**
 * @param {NewEvent} event
 * @param {string} token
 * @returns {Promise<AdminEvent>} The created event, in the admin list shape.
 */
export async function createEvent(event, token) {
  const { data } = await request('/api/admin/events', { method: 'POST', body: event, token })
  return /** @type {AdminEvent} */ (data)
}

/**
 * @param {BookingQuery} query
 * @param {string} token
 * @param {AbortSignal} [signal]
 * @returns {Promise<BookingPage>} One page of bookings, newest first, emails masked.
 */
export async function listBookings({ status, eventId, page = 1, perPage = 20 }, token, signal) {
  const params = new URLSearchParams({ page: String(page), per_page: String(perPage) })
  if (status) params.set('status', status)
  if (eventId) params.set('event_id', String(eventId))
  const { data } = await request(`/api/admin/bookings?${params}`, { token, signal })
  return /** @type {BookingPage} */ (data)
}

/**
 * @param {string} token
 * @param {AbortSignal} [signal]
 * @returns {Promise<BookingSummary>} Counts by status and confirmed sales per currency.
 */
export async function getBookingSummary(token, signal) {
  const { data } = await request('/api/admin/bookings/summary', { token, signal })
  return /** @type {BookingSummary} */ (data)
}

/**
 * @param {string} bookingId
 * @param {string} token
 * @param {AbortSignal} [signal]
 * @returns {Promise<AdminBookingDetail>} One booking's lifecycle and its outbox state.
 */
export async function getAdminBooking(bookingId, token, signal) {
  const { data } = await request(`/api/admin/bookings/${encodeURIComponent(bookingId)}`, {
    token,
    signal,
  })
  return /** @type {AdminBookingDetail} */ (data)
}
