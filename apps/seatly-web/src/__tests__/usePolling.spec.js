// The polling loop: task-chosen delays, pause while hidden, and full cleanup on unmount.
import { mount } from '@vue/test-utils'
import { defineComponent, h, onMounted } from 'vue'
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest'
import { usePolling } from '@/composables/usePolling.js'

/** @param {(signal: AbortSignal) => Promise<number | null>} task */
function mountPoller(task) {
  return mount(
    defineComponent({
      setup() {
        const polling = usePolling(task)
        onMounted(polling.start)
        return () => h('div')
      },
    }),
  )
}

/** @param {'visible' | 'hidden'} state */
function setVisibility(state) {
  Object.defineProperty(document, 'visibilityState', { value: state, configurable: true })
  document.dispatchEvent(new Event('visibilitychange'))
}

describe('usePolling', () => {
  beforeEach(() => vi.useFakeTimers())
  afterEach(() => {
    vi.useRealTimers()
    setVisibility('visible')
  })

  it('runs at once, then after the delay the task returns, until it returns null', async () => {
    const task = vi.fn().mockResolvedValueOnce(1_000).mockResolvedValueOnce(null)
    const wrapper = mountPoller(task)
    await vi.advanceTimersByTimeAsync(0)
    expect(task).toHaveBeenCalledTimes(1)
    await vi.advanceTimersByTimeAsync(1_000)
    expect(task).toHaveBeenCalledTimes(2)
    await vi.advanceTimersByTimeAsync(10_000)
    expect(task).toHaveBeenCalledTimes(2)
    wrapper.unmount()
  })

  it('waits while the tab is hidden and resumes when it is shown', async () => {
    const task = vi.fn().mockResolvedValue(1_000)
    const wrapper = mountPoller(task)
    await vi.advanceTimersByTimeAsync(0)
    setVisibility('hidden')
    await vi.advanceTimersByTimeAsync(5_000)
    expect(task).toHaveBeenCalledTimes(1)
    setVisibility('visible')
    await vi.advanceTimersByTimeAsync(0)
    expect(task).toHaveBeenCalledTimes(2)
    wrapper.unmount()
  })

  it('stops, aborts the task and clears its timer on unmount', async () => {
    /** @type {AbortSignal | undefined} */
    let seen
    const task = vi.fn(async (/** @type {AbortSignal} */ signal) => {
      seen = signal
      return 1_000
    })
    const wrapper = mountPoller(task)
    await vi.advanceTimersByTimeAsync(0)
    wrapper.unmount()
    expect(seen?.aborted).toBe(true)
    expect(vi.getTimerCount()).toBe(0)
    await vi.advanceTimersByTimeAsync(5_000)
    expect(task).toHaveBeenCalledTimes(1)
  })
})
