// One admin API read with loading and error state. Sends the tab's admin token; a 401 or a
// disabled admin API ends the session (the gate appears), anything else becomes a message.
import { onScopeDispose, ref, shallowRef } from 'vue'
import { describeError } from '@/api/errors.js'
import { useAdminSessionStore } from '@/stores/adminSession.store.js'

/**
 * @template T
 * @typedef {object} AdminRequest
 * @property {import('vue').ShallowRef<T | null>} data
 * @property {import('vue').Ref<boolean>} loading
 * @property {import('vue').Ref<string | null>} error
 * @property {() => Promise<void>} refresh
 */

/**
 * @template T
 * @param {(token: string, signal: AbortSignal) => Promise<T>} loader
 * @param {{ immediate?: boolean }} [options] Load at once (default true).
 * @returns {AdminRequest<T>} Reactive request state.
 */
export function useAdminRequest(loader, { immediate = true } = {}) {
  const session = useAdminSessionStore()
  /** @type {import('vue').ShallowRef<T | null>} */
  const data = shallowRef(null)
  const loading = ref(false)
  /** @type {import('vue').Ref<string | null>} */
  const error = ref(null)
  /** @type {AbortController | null} */
  let controller = null

  async function refresh() {
    const token = session.token
    if (token === null) return
    controller?.abort()
    const current = new AbortController()
    controller = current
    loading.value = true
    try {
      data.value = await loader(token, current.signal)
      error.value = null
    } catch (caught) {
      if (current.signal.aborted) return
      if (!session.handle(caught)) error.value = describeError(caught)
    } finally {
      if (controller === current) loading.value = false
    }
  }

  onScopeDispose(() => controller?.abort())
  if (immediate) void refresh()
  return { data, loading, error, refresh }
}
