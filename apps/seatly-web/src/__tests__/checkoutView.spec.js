// Checkout against a mocked API: one request per double-click, identical retries, and a decline.
import { flushPromises, mount } from '@vue/test-utils'
import { createPinia, setActivePinia } from 'pinia'
import { createMemoryHistory, createRouter } from 'vue-router'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import CheckoutView from '@/views/CheckoutView.vue'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'

const BOOKING_ID = '7d7c302c-a857-42a0-a0e9-a28fcd26e82b'
const booking = {
  id: BOOKING_ID,
  event_id: 1,
  seat_id: 99,
  status: 'PENDING',
  payment_status: null,
  hold_expires_at: new Date(Date.now() + 600_000).toISOString(),
  created_at: new Date().toISOString(),
  amount_minor: 2400,
  currency: 'SGD',
  event_title: 'Lantern Quartet',
  event_starts_at: '2027-01-08T19:00:00Z',
  confirmed_at: null,
}
const seats = [{ id: 99, section: 'B', row_label: '5', seat_number: '9', availability: 'HELD' }]

/**
 * @param {number} status
 * @param {unknown} body
 * @param {Record<string, string>} [headers]
 */
function reply(status, body, headers = {}) {
  return new Response(JSON.stringify(body), { status, headers })
}

/**
 * Route fetch calls: booking and seat reads succeed, checkout replies come from the queue.
 * @param {Array<() => Response>} checkoutReplies
 */
function mockApi(checkoutReplies) {
  const fetchMock = vi.fn(async (/** @type {string} */ url, /** @type {RequestInit} */ init) => {
    if (url.endsWith('/checkout')) {
      const next = checkoutReplies.shift()
      if (!next) throw new Error('Unexpected checkout call')
      return next()
    }
    if (url === `/api/bookings/${BOOKING_ID}`) return reply(200, booking)
    if (url === '/api/events/1/seats') return reply(200, seats)
    throw new Error(`Unexpected ${init?.method ?? 'GET'} ${url}`)
  })
  vi.stubGlobal('fetch', fetchMock)
  return fetchMock
}

/** @param {ReturnType<typeof mockApi>} fetchMock */
function checkoutCalls(fetchMock) {
  return fetchMock.mock.calls
    .filter(([url]) => url.endsWith('/checkout'))
    .map(([, init]) => ({
      key: /** @type {Record<string, string>} */ (init.headers)['Idempotency-Key'],
      body: init.body,
    }))
}

async function mountCheckout() {
  const pinia = createPinia()
  setActivePinia(pinia)
  useBookingSessionStore().remember(BOOKING_ID, 'secret-token')
  const blank = { render: () => null }
  const router = createRouter({
    history: createMemoryHistory(),
    routes: [
      { path: '/', component: blank },
      { path: '/events/:eventId', component: blank },
      { path: '/bookings/:bookingId/checkout', name: 'checkout', component: blank },
      { path: '/bookings/:bookingId', name: 'booking', component: blank },
    ],
  })
  await router.push(`/bookings/${BOOKING_ID}/checkout`)
  const wrapper = mount(CheckoutView, {
    props: { bookingId: BOOKING_ID },
    global: { plugins: [pinia, router] },
  })
  await flushPromises()
  return { wrapper, router }
}

/** @param {import('@vue/test-utils').VueWrapper} wrapper */
function payButton(wrapper) {
  const button = wrapper.findAll('button').find((node) => node.text().startsWith('Pay'))
  if (!button) throw new Error('Pay button not rendered')
  return button
}

describe('CheckoutView', () => {
  beforeEach(() => {
    sessionStorage.clear()
    vi.useFakeTimers({ toFake: ['setTimeout', 'clearTimeout', 'setInterval', 'clearInterval'] })
  })
  afterEach(() => {
    vi.useRealTimers()
    vi.unstubAllGlobals()
  })

  it('sends a single checkout request when Pay is clicked twice', async () => {
    const fetchMock = mockApi([() => reply(200, { ...booking, status: 'CONFIRMED' })])
    const { wrapper, router } = await mountCheckout()

    const button = payButton(wrapper)
    await Promise.all([button.trigger('click'), button.trigger('click')])
    await flushPromises()

    expect(checkoutCalls(fetchMock)).toHaveLength(1)
    expect(router.currentRoute.value.name).toBe('booking')
    wrapper.unmount()
  })

  it('retries a 503 with the same idempotency key and body', async () => {
    const fetchMock = mockApi([
      () => reply(503, { title: 'Service Unavailable', detail: 'try later' }),
      () => reply(200, { ...booking, status: 'CONFIRMED' }),
    ])
    const { wrapper } = await mountCheckout()

    await payButton(wrapper).trigger('click')
    await flushPromises()
    await vi.advanceTimersByTimeAsync(1_000)
    await flushPromises()

    const calls = checkoutCalls(fetchMock)
    expect(calls).toHaveLength(2)
    expect(calls[1]).toEqual(calls[0])
    expect(calls[0]?.body).toBe('{"card_token":"tok_visa"}')
    wrapper.unmount()
  })

  it('shows the declined state after a 402', async () => {
    mockApi([
      () =>
        reply(402, { title: 'Payment Required', detail: 'Payment declined.', status: 'FAILED' }),
    ])
    const { wrapper } = await mountCheckout()

    await wrapper.get('input[value=tok_decline]').setValue()
    await payButton(wrapper).trigger('click')
    await flushPromises()

    expect(wrapper.text()).toContain('Payment was declined. Your seat has been released.')
    expect(wrapper.text()).toContain('Choose another seat')
    wrapper.unmount()
  })
})
