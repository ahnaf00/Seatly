// Run a task repeatedly. The task decides its own next delay (or stops by returning null).
// Polling pauses while the tab is hidden, resumes at once when it is shown, and stops on unmount.
import { onScopeDispose, ref } from 'vue'

/**
 * @typedef {object} Polling
 * @property {() => void} start Begin polling now (no-op if already active).
 * @property {() => void} stop Stop and cancel any task in flight.
 * @property {() => void} runNow Run immediately instead of waiting for the timer.
 * @property {import('vue').Ref<boolean>} active
 */

/**
 * @param {(signal: AbortSignal) => Promise<number | null>} task Returns ms until the next run, or null to stop.
 * @returns {Polling} Controls for the loop.
 */
export function usePolling(task) {
  const active = ref(false)
  /** @type {ReturnType<typeof setTimeout> | undefined} */
  let timer
  /** @type {AbortController | null} */
  let controller = null
  let running = false
  let dueWhileHidden = false

  async function run() {
    if (!active.value || running) return
    clearTimeout(timer)
    if (document.visibilityState === 'hidden') {
      dueWhileHidden = true
      return
    }
    running = true
    controller = new AbortController()
    /** @type {number | null} */
    let delay
    try {
      delay = await task(controller.signal)
    } catch {
      delay = null
    } finally {
      running = false
    }
    if (!active.value) return
    if (delay === null) {
      active.value = false
      return
    }
    timer = setTimeout(run, delay)
  }

  function onVisibilityChange() {
    if (document.visibilityState === 'visible' && dueWhileHidden) {
      dueWhileHidden = false
      void run()
    }
  }

  function start() {
    if (active.value) return
    active.value = true
    document.addEventListener('visibilitychange', onVisibilityChange)
    void run()
  }

  function stop() {
    active.value = false
    clearTimeout(timer)
    controller?.abort()
    document.removeEventListener('visibilitychange', onVisibilityChange)
  }

  function runNow() {
    void run()
  }

  onScopeDispose(stop)
  return { start, stop, runNow, active }
}
