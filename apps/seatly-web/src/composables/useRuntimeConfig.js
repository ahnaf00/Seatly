// Runtime settings read from /config.json (FR-WEB-09). The web container writes that file at
// start-up from SEATLY_ENVIRONMENT, so one image serves LOCAL, DEV and PROD. Read once per page load.
import { readonly, ref } from 'vue'

/** @typedef {'local' | 'dev' | 'prod'} Environment */

const ENVIRONMENTS = /** @type {const} */ (['local', 'dev', 'prod'])

/** @type {import('vue').Ref<Environment | null>} */
const environment = ref(null)
/** @type {Promise<void> | null} */
let loading = null

/**
 * @param {unknown} value Parsed /config.json body.
 * @returns {Environment | null} The environment, or null when the file is missing or invalid.
 */
export function parseEnvironment(value) {
  if (!value || typeof value !== 'object') return null
  const candidate = /** @type {Record<string, unknown>} */ (value).environment
  return ENVIRONMENTS.find((name) => name === candidate) ?? null
}

async function load() {
  try {
    const response = await fetch('/config.json', {
      headers: { Accept: 'application/json' },
      cache: 'no-store',
    })
    environment.value = response.ok ? parseEnvironment(await response.json()) : null
  } catch {
    environment.value = null
  }
}

/**
 * @returns {{ environment: Readonly<import('vue').Ref<Environment | null>> }} The environment,
 *   null until loaded or when the configuration is unavailable.
 */
export function useRuntimeConfig() {
  loading ??= load()
  return { environment: readonly(environment) }
}
