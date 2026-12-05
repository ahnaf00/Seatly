// One error type for every failed API call, built from the backend's problem+json body.

/**
 * @typedef {object} ApiErrorInit
 * @property {number} status HTTP status, or 0 when the request never got a response.
 * @property {string} title
 * @property {string} detail
 * @property {number | null} [retryAfterSeconds] Parsed Retry-After header, when present.
 * @property {string | null} [correlationId]
 * @property {string | null} [bookingStatus] Booking state the backend adds to checkout 402/409 errors.
 */

export class ApiError extends Error {
  /** @param {ApiErrorInit} init */
  constructor({
    status,
    title,
    detail,
    retryAfterSeconds = null,
    correlationId = null,
    bookingStatus = null,
  }) {
    super(detail || title)
    this.name = 'ApiError'
    this.status = status
    this.title = title
    this.detail = detail
    this.retryAfterSeconds = retryAfterSeconds
    this.correlationId = correlationId
    this.bookingStatus = bookingStatus
  }

  /** @returns {boolean} True when the request failed before any HTTP response (offline, timeout). */
  get isNetworkError() {
    return this.status === 0
  }
}

/**
 * Turn any thrown value into a sentence a customer can act on.
 * @param {unknown} error Value caught from an API call.
 * @returns {string} Plain-language message.
 */
export function describeError(error) {
  if (!(error instanceof ApiError)) return 'Something went wrong. Please try again.'
  if (error.isNetworkError) return 'We could not reach Seatly. Check your connection and try again.'
  if (error.status === 404) return 'We could not find that. It may have been removed.'
  if (error.status >= 500) return 'Seatly is busy right now. Please try again in a moment.'
  return error.detail || 'Something went wrong. Please try again.'
}
