// FR-WEB-09 helpers: the runtime environment badge, catalogue availability counts and toasts.
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { parseEnvironment } from '@/composables/useRuntimeConfig.js'
import { countAvailable } from '@/composables/useAvailability.js'
import { useUiStore } from '@/stores/ui.store.js'
import { onReachability, request } from '@/api/http.js'

describe('parseEnvironment', () => {
  it('accepts only local, dev or prod from /config.json', () => {
    expect(parseEnvironment({ environment: 'local' })).toBe('local')
    expect(parseEnvironment({ environment: 'dev' })).toBe('dev')
    expect(parseEnvironment({ environment: 'prod' })).toBe('prod')
    expect(parseEnvironment({ environment: 'PROD' })).toBeNull()
    expect(parseEnvironment({ environment: 'staging' })).toBeNull()
    expect(parseEnvironment({})).toBeNull()
    expect(parseEnvironment('<!doctype html>')).toBeNull()
    expect(parseEnvironment(null)).toBeNull()
  })
})

describe('countAvailable', () => {
  it('counts only seats a customer could select now', () => {
    /** @type {import('@/types/seat.js').Seat[]} */
    const seats = [
      { id: 1, section: 'A', row_label: '1', seat_number: '1', availability: 'AVAILABLE' },
      { id: 2, section: 'A', row_label: '1', seat_number: '2', availability: 'HELD' },
      { id: 3, section: 'A', row_label: '1', seat_number: '3', availability: 'SOLD' },
      { id: 4, section: 'A', row_label: '1', seat_number: '4', availability: 'AVAILABLE' },
    ]
    expect(countAvailable(seats)).toEqual({ total: 4, available: 2 })
    expect(countAvailable([])).toEqual({ total: 0, available: 0 })
  })
})

describe('ui store notify', () => {
  beforeEach(() => setActivePinia(createPinia()))

  it('gives every toast a new id and a tone, defaulting to info', () => {
    const ui = useUiStore()
    ui.notify('Saved')
    const first = ui.toast
    ui.notify('Saved', 'success')
    expect(first?.tone).toBe('info')
    expect(ui.toast).toMatchObject({ message: 'Saved', tone: 'success' })
    expect(ui.toast?.id).not.toBe(first?.id)
  })
})

describe('onReachability', () => {
  afterEach(() => vi.unstubAllGlobals())

  it('reports any HTTP response as reachable and a network failure as unreachable', async () => {
    /** @type {boolean[]} */
    const seen = []
    const stop = onReachability((reachable) => seen.push(reachable))
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => new Response('{"title":"Unavailable"}', { status: 503 })),
    )
    await expect(request('/api/events')).rejects.toThrow()
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => {
        throw new TypeError('Failed to fetch')
      }),
    )
    await expect(request('/api/events')).rejects.toThrow()
    stop()
    expect(seen).toEqual([true, false])
  })
})
