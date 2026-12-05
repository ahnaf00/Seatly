// Shared loading / data / error state for one API read, cancelled when the component unmounts.
import { onScopeDispose, ref, shallowRef } from 'vue'
import { describeError } from '@/api/errors.js'

/**
 * @template T
 * @typedef {object} RequestState
 * @property {import('vue').ShallowRef<T | null>} data Last successful result.
 * @property {import('vue').Ref<boolean>} loading
 * @property {import('vue').Ref<string | null>} error Plain-language message for the last failure.
 * @property {import('vue').ShallowRef<unknown>} failure The raw error, for status checks.
 * @property {() => Promise<void>} refresh Load again, cancelling any request still in flight.
 */

/**
 * @template T
 * @param {(signal: AbortSignal) => Promise<T>} loader
 * @param {{ immediate?: boolean }} [options] Load at once (default true).
 * @returns {RequestState<T>} Reactive request state.
 */
export function useRequest(loader, { immediate = true } = {}) {
  /** @type {import('vue').ShallowRef<T | null>} */
  const data = shallowRef(null)
  const loading = ref(false)
  /** @type {import('vue').Ref<string | null>} */
  const error = ref(null)
  /** @type {import('vue').ShallowRef<unknown>} */
  const failure = shallowRef(null)
  /** @type {AbortController | null} */
  let controller = null

  async function refresh() {
    controller?.abort()
    const current = new AbortController()
    controller = current
    loading.value = true
    try {
      data.value = await loader(current.signal)
      error.value = null
      failure.value = null
    } catch (caught) {
      if (current.signal.aborted) return
      error.value = describeError(caught)
      failure.value = caught
    } finally {
      if (controller === current) loading.value = false
    }
  }

  onScopeDispose(() => controller?.abort())
  if (immediate) void refresh()

  return { data, loading, error, failure, refresh }
}
