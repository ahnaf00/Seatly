// Cover deadline drift, accessible thresholds, expiry notification and timer cleanup.
import { mount } from '@vue/test-utils'
import { nextTick } from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import CountdownRing from '@/components/booking/CountdownRing.vue'

const START = Date.parse('2027-01-01T12:00:00Z')
const SECOND = 1_000
/** @param {number} seconds */
function at(seconds) {
  return new Date(START + seconds * SECOND).toISOString()
}
describe('hold countdown', () => {
  beforeEach(() => {
    vi.useFakeTimers()
    vi.setSystemTime(START)
  })
  afterEach(() => {
    vi.useRealTimers()
  })

  it('updates the visual clock but announces only urgency thresholds', async () => {
    const ring = mount(CountdownRing, { props: { expiresAt: at(121), startedAt: at(-59) } })
    expect(ring.get('[role=timer]').text()).toBe('02:01')
    expect(ring.attributes('data-tone')).toBe('normal')
    expect(ring.get('[aria-live=polite]').text()).toBe('')
    await vi.advanceTimersByTimeAsync(SECOND)
    expect(ring.get('[role=timer]').text()).toBe('02:00')
    const warning = ring.get('[aria-live=polite]').text()
    expect(warning).toMatch(/Two minutes/)
    await vi.advanceTimersByTimeAsync(SECOND)
    expect(ring.get('[aria-live=polite]').text()).toBe(warning)
    await vi.advanceTimersByTimeAsync(89 * SECOND)
    expect(ring.attributes('data-tone')).toBe('urgent')
    expect(ring.get('[aria-live=polite]').text()).toMatch(/Thirty seconds/)
    await vi.advanceTimersByTimeAsync(31 * SECOND)
    expect(ring.get('[role=timer]').text()).toBe('00:00')
    expect(ring.emitted('expired')).toHaveLength(1)
    ring.unmount()
    expect(vi.getTimerCount()).toBe(0)
  })

  it('recalculates from wall time when a tab resumes', async () => {
    const ring = mount(CountdownRing, { props: { expiresAt: at(600) } })
    vi.setSystemTime(START + 601 * SECOND)
    document.dispatchEvent(new Event('visibilitychange'))
    await nextTick()
    expect(ring.emitted('expired')).toHaveLength(1)
    expect(ring.attributes('data-tone')).toBe('expired')
    ring.unmount()
  })
})
