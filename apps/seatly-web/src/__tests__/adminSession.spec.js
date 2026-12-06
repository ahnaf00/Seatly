// Admin token handling (FR-ADM-07): checked against both admin APIs, kept only in this tab's
// sessionStorage under its own key, sent only as a Bearer header, and cleared on 401 or 503.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { ApiError } from '@/api/errors.js'
import {
  ADMIN_STORAGE_KEY,
  failureReason,
  useAdminSessionStore,
} from '@/stores/adminSession.store.js'
import { SESSION_STORAGE_KEY } from '@/stores/bookingSession.store.js'

const TOKEN = 'a'.repeat(64)

/**
 * @param {number} status
 * @param {unknown} body
 */
function reply(status, body) {
  return new Response(JSON.stringify(body), { status })
}

describe('admin session store', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
  })
  afterEach(() => vi.unstubAllGlobals())

  it('checks both admin APIs with a Bearer header and keeps the token in sessionStorage only', async () => {
    /** @type {import('vitest').Mock<(url: string, init: RequestInit) => Promise<Response>>} */
    const fetchMock = vi.fn(async (url) =>
      url.endsWith('/summary')
        ? reply(200, { counts: {}, confirmed_sales: [], total: 0 })
        : reply(200, []),
    )
    vi.stubGlobal('fetch', fetchMock)
    const session = useAdminSessionStore()

    expect(await session.signIn(TOKEN)).toBe(true)
    const urls = fetchMock.mock.calls.map(([url]) => url)
    expect(urls.sort()).toEqual(['/api/admin/bookings/summary', '/api/admin/events'])
    for (const [url, init] of fetchMock.mock.calls) {
      expect(url).not.toContain(TOKEN)
      const headers = /** @type {Record<string, string>} */ (init.headers)
      expect(headers.Authorization).toBe(`Bearer ${TOKEN}`)
    }
    expect(sessionStorage.getItem(ADMIN_STORAGE_KEY)).toBe(TOKEN)
    expect(ADMIN_STORAGE_KEY).not.toBe(SESSION_STORAGE_KEY)
    expect(localStorage.getItem(ADMIN_STORAGE_KEY)).toBeNull()
  })

  it('reports a rejected token and stores nothing', async () => {
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => reply(401, { title: 'Unauthorized', detail: 'Unauthorized' })),
    )
    const session = useAdminSessionStore()
    expect(await session.signIn('wrong-token')).toBe(false)
    expect(session.notice).toBe('rejected')
    expect(session.token).toBeNull()
    expect(sessionStorage.getItem(ADMIN_STORAGE_KEY)).toBeNull()
  })

  it('ends the session when a later call is rejected or the admin API is disabled', () => {
    const session = useAdminSessionStore()
    sessionStorage.setItem(ADMIN_STORAGE_KEY, TOKEN)
    session.token = TOKEN
    expect(session.handle(new ApiError({ status: 500, title: 'Error', detail: '' }))).toBe(false)
    expect(session.token).toBe(TOKEN)
    expect(
      session.handle(
        new ApiError({ status: 503, title: 'Unavailable', detail: 'Admin API is disabled.' }),
      ),
    ).toBe(true)
    expect(session.notice).toBe('disabled')
    expect(session.token).toBeNull()
    expect(sessionStorage.getItem(ADMIN_STORAGE_KEY)).toBeNull()
  })

  it('tells a disabled admin API apart from other failures', () => {
    expect(failureReason(new ApiError({ status: 401, title: '', detail: '' }))).toBe('rejected')
    expect(
      failureReason(new ApiError({ status: 503, title: '', detail: 'Admin API is disabled.' })),
    ).toBe('disabled')
    expect(
      failureReason(
        new ApiError({ status: 503, title: '', detail: 'The database is unavailable.' }),
      ),
    ).toBe('failed')
    expect(failureReason(new ApiError({ status: 0, title: 'Network error', detail: '' }))).toBe(
      'unreachable',
    )
    expect(failureReason(new Error('boom'))).toBe('failed')
  })
})
