// The only place in the app that calls fetch(). Adds JSON and correlation headers, enforces a
// timeout, and converts every non-2xx response into an ApiError.
import { ApiError } from './errors.js'

export const REQUEST_TIMEOUT_MS = 15_000

/** @type {Set<(reachable: boolean) => void>} */
const reachabilityListeners = new Set()

/**
 * Observe whether API calls reach the server: true for any HTTP response, false for a network
 * failure or timeout. Lets the header's API indicator reuse the app's own traffic.
 * @param {(reachable: boolean) => void} listener
 * @returns {() => void} Unsubscribe.
 */
export function onReachability(listener) {
  reachabilityListeners.add(listener)
  return () => reachabilityListeners.delete(listener)
}

/** @param {boolean} reachable */
function reportReachability(reachable) {
  for (const listener of reachabilityListeners) listener(reachable)
}

/**
 * @typedef {object} RequestOptions
 * @property {'GET' | 'POST'} [method]
 * @property {unknown} [body] Serialised as JSON when present.
 * @property {string} [token] Booking access token, sent as a Bearer credential.
 * @property {Record<string, string>} [headers] Extra headers, e.g. Idempotency-Key.
 * @property {AbortSignal} [signal] Caller's cancellation signal (component unmount).
 * @property {number} [timeoutMs]
 */

/**
 * @template T
 * @typedef {object} ApiResponse
 * @property {number} status
 * @property {T} data
 * @property {number | null} retryAfterSeconds
 */

/**
 * Parse a Retry-After header given in seconds. HTTP dates are not used by Seatly's APIs.
 * @param {string | null} value Raw header value.
 * @returns {number | null} Whole seconds, or null when absent or invalid.
 */
export function parseRetryAfter(value) {
  if (value === null || value.trim() === '') return null
  const seconds = Number(value)
  return Number.isFinite(seconds) && seconds >= 0 ? Math.ceil(seconds) : null
}

/**
 * Send one request to a same-origin /api path.
 * @template T
 * @param {string} path Relative path starting with /api/.
 * @param {RequestOptions} [options]
 * @returns {Promise<ApiResponse<T>>} Parsed JSON body with status and Retry-After.
 * @throws {ApiError} For any non-2xx status, network failure or timeout.
 * @throws {DOMException} AbortError when the caller's own signal aborts.
 */
export async function request(path, options = {}) {
  const {
    method = 'GET',
    body,
    token,
    headers = {},
    signal,
    timeoutMs = REQUEST_TIMEOUT_MS,
  } = options

  // Combine the caller's signal with our timeout so either can cancel the request.
  const controller = new AbortController()
  const onCallerAbort = () => controller.abort(signal?.reason)
  signal?.addEventListener('abort', onCallerAbort, { once: true })
  if (signal?.aborted) controller.abort(signal.reason)
  let timedOut = false
  const timer = setTimeout(() => {
    timedOut = true
    controller.abort()
  }, timeoutMs)

  /** @type {Record<string, string>} */
  const allHeaders = {
    Accept: 'application/json',
    'X-Correlation-Id': crypto.randomUUID(),
    ...headers,
  }
  if (body !== undefined) allHeaders['Content-Type'] = 'application/json'
  if (token) allHeaders.Authorization = `Bearer ${token}`

  try {
    const response = await fetch(path, {
      method,
      headers: allHeaders,
      body: body === undefined ? undefined : JSON.stringify(body),
      signal: controller.signal,
    })
    reportReachability(true)
    const retryAfterSeconds = parseRetryAfter(response.headers.get('Retry-After'))
    const data = await readJson(response)

    if (!response.ok) {
      const problem = /** @type {Record<string, unknown>} */ (data ?? {})
      throw new ApiError({
        status: response.status,
        title: typeof problem.title === 'string' ? problem.title : response.statusText,
        detail: typeof problem.detail === 'string' ? problem.detail : '',
        retryAfterSeconds,
        correlationId:
          response.headers.get('X-Correlation-Id') ??
          (typeof problem.correlation_id === 'string' ? problem.correlation_id : null),
        // booking-service replaces the numeric "status" with the booking state on checkout errors.
        bookingStatus: typeof problem.status === 'string' ? problem.status : null,
      })
    }
    return { status: response.status, data: /** @type {T} */ (data), retryAfterSeconds }
  } catch (error) {
    if (error instanceof ApiError) throw error
    if (signal?.aborted) throw error
    reportReachability(false)
    throw new ApiError({
      status: 0,
      title: timedOut ? 'Request timed out' : 'Network error',
      detail: '',
    })
  } finally {
    clearTimeout(timer)
    signal?.removeEventListener('abort', onCallerAbort)
  }
}

/**
 * @param {Response} response
 * @returns {Promise<unknown>} Parsed JSON, or null for an empty or non-JSON body.
 */
async function readJson(response) {
  const text = await response.text()
  if (text === '') return null
  try {
    return JSON.parse(text)
  } catch {
    return null
  }
}
