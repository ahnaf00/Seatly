// One idempotency key per booking: created once, persisted, and reused with the original card.
import { beforeEach, describe, expect, it } from 'vitest'
import { createPinia, setActivePinia } from 'pinia'
import { SESSION_STORAGE_KEY, useBookingSessionStore } from '@/stores/bookingSession.store.js'

describe('booking session store', () => {
  beforeEach(() => {
    sessionStorage.clear()
    setActivePinia(createPinia())
  })

  it('keeps the access token for this tab only', () => {
    const store = useBookingSessionStore()
    store.remember('b1', 'secret')
    expect(store.tokenFor('b1')).toBe('secret')
    expect(store.tokenFor('other')).toBeNull()
  })

  it('creates the key once and locks the first card choice', () => {
    const store = useBookingSessionStore()
    store.remember('b1', 'secret')
    expect(store.attemptFor('b1')).toBeNull()

    const first = store.startCheckout('b1', 'tok_decline')
    const retry = store.startCheckout('b1', 'tok_visa')
    expect(retry).toEqual(first)
    expect(first.cardToken).toBe('tok_decline')
    expect(first.idempotencyKey.length).toBeGreaterThanOrEqual(8)
  })

  it('survives a page refresh through sessionStorage', () => {
    const store = useBookingSessionStore()
    store.remember('b1', 'secret')
    const attempt = store.startCheckout('b1', 'tok_visa')
    expect(sessionStorage.getItem(SESSION_STORAGE_KEY)).toContain(attempt.idempotencyKey)

    setActivePinia(createPinia())
    const reloaded = useBookingSessionStore()
    expect(reloaded.tokenFor('b1')).toBe('secret')
    expect(reloaded.attemptFor('b1')).toEqual(attempt)
  })
})
