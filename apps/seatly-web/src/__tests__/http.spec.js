// The fetch wrapper: headers it sends, problem+json parsing, Retry-After and failure modes.
import { afterEach, describe, expect, it, vi } from 'vitest'
import { parseRetryAfter, request } from '@/api/http.js'
import { ApiError } from '@/api/errors.js'

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/

/**
 * @param {number} status
 * @param {unknown} body
 * @param {Record<string, string>} [headers]
 */
function reply(status, body, headers = {}) {
  return new Response(body === undefined ? '' : JSON.stringify(body), { status, headers })
}

/** @returns {RequestInit} Options of the first fetch call. */
function firstInit() {
  return /** @type {RequestInit} */ (vi.mocked(fetch).mock.calls[0]?.[1])
}

afterEach(() => vi.unstubAllGlobals())

describe('request', () => {
  it('sends JSON, a correlation ID and the bearer token', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => reply(201, { id: 'b1' })),
    )
    const result = await request('/api/bookings', {
      method: 'POST',
      body: { a: 1 },
      token: 'secret',
    })

    expect(result).toEqual({ status: 201, data: { id: 'b1' }, retryAfterSeconds: null })
    const init = firstInit()
    const headers = /** @type {Record<string, string>} */ (init.headers)
    expect(vi.mocked(fetch).mock.calls[0]?.[0]).toBe('/api/bookings')
    expect(headers['X-Correlation-Id']).toMatch(UUID)
    expect(headers.Authorization).toBe('Bearer secret')
    expect(headers['Content-Type']).toBe('application/json')
    expect(init.body).toBe('{"a":1}')
  })

  it('turns problem+json into an ApiError, keeping the booking state and Retry-After', async () => {
    const problem = { title: 'Conflict', status: 'PENDING', detail: 'checkout in progress' }
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => reply(409, problem, { 'Retry-After': '1', 'X-Correlation-Id': 'c-1' })),
    )

    const error = await request('/api/bookings/b1/checkout', { method: 'POST' }).catch((e) => e)
    expect(error).toBeInstanceOf(ApiError)
    expect(error).toMatchObject({
      status: 409,
      title: 'Conflict',
      detail: 'checkout in progress',
      bookingStatus: 'PENDING',
      retryAfterSeconds: 1,
      correlationId: 'c-1',
    })
  })

  it('reports a network failure as status 0', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => Promise.reject(new TypeError('Failed to fetch'))),
    )
    const error = await request('/api/events').catch((e) => e)
    expect(error).toBeInstanceOf(ApiError)
    expect(error.status).toBe(0)
    expect(error.isNetworkError).toBe(true)
  })

  it('rethrows the abort when the caller cancels', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(
        (_url, /** @type {RequestInit} */ init) =>
          new Promise((_resolve, reject) =>
            init.signal?.addEventListener('abort', () =>
              reject(new DOMException('Aborted', 'AbortError')),
            ),
          ),
      ),
    )
    const controller = new AbortController()
    const pending = request('/api/events', { signal: controller.signal })
    controller.abort()
    await expect(pending).rejects.not.toBeInstanceOf(ApiError)
  })
})

describe('parseRetryAfter', () => {
  it('accepts whole seconds and ignores anything else', () => {
    expect(parseRetryAfter('2')).toBe(2)
    expect(parseRetryAfter(null)).toBeNull()
    expect(parseRetryAfter('soon')).toBeNull()
  })
})
