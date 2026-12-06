// The header's API reachability indicator (FR-WEB-09). It listens to the app's own API traffic
// and sends its own light check (GET /api/events) only when nothing has reached the API for
// 30 seconds. Checks pause while the tab is hidden. One indicator is shared by every component.
import { effectScope, ref } from 'vue'
import { onReachability, request } from '@/api/http.js'
import { usePolling } from './usePolling.js'

export const API_STATUS_INTERVAL_MS = 30_000
// Give the page's own first requests a moment to report before checking on our own.
const FIRST_CHECK_DELAY_MS = 3_000
const CHECK_TIMEOUT_MS = 5_000

/** @typedef {'checking' | 'reachable' | 'unreachable'} ApiStatus */

/** @type {import('vue').Ref<ApiStatus>} */
const status = ref('checking')
let lastReportAt = 0
let started = false

/**
 * Measure one round trip to the public catalogue.
 * @param {AbortSignal} [signal]
 * @returns {Promise<number | null>} Latency in milliseconds, or null when unreachable.
 */
export async function probePublicApi(signal) {
  const startedAt = performance.now()
  try {
    await request('/api/events', { signal, timeoutMs: CHECK_TIMEOUT_MS })
    return Math.round(performance.now() - startedAt)
  } catch {
    return null
  }
}

/**
 * @returns {{ status: import('vue').Ref<ApiStatus> }} Shared, live reachability state.
 */
export function useApiStatus() {
  if (!started) {
    started = true
    onReachability((reachable) => {
      lastReportAt = Date.now()
      status.value = reachable ? 'reachable' : 'unreachable'
    })
    let first = true
    // Detached scope: the indicator outlives any single component and runs for the page's lifetime.
    effectScope(true).run(() => {
      usePolling(async (signal) => {
        if (first) {
          first = false
          return FIRST_CHECK_DELAY_MS
        }
        const quietFor = Date.now() - lastReportAt
        if (quietFor < API_STATUS_INTERVAL_MS) return API_STATUS_INTERVAL_MS - quietFor
        await probePublicApi(signal)
        return API_STATUS_INTERVAL_MS
      }).start()
    })
  }
  return { status }
}
