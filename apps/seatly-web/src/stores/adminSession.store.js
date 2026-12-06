// The admin token for this browser tab (FR-ADM-07). Kept only in sessionStorage, under its own
// key, apart from customer booking tokens. It is sent only as a Bearer header to /api/admin/*,
// never logged and never put in a URL. A 401 anywhere clears it and returns to the gate.
import { defineStore } from 'pinia'
import { ref } from 'vue'
import { getBookingSummary, listAdminEvents } from '@/api/admin.api.js'
import { ApiError } from '@/api/errors.js'

export const ADMIN_STORAGE_KEY = 'seatly.admin'
// The services' problem detail when ADMIN_API_TOKEN is unset or too short (FR-ADM-01).
export const ADMIN_DISABLED_DETAIL = 'Admin API is disabled.'

/** @typedef {'rejected' | 'disabled' | 'unreachable' | 'failed' | 'signed-out'} GateNotice */

/**
 * Classify an admin API failure.
 * @param {unknown} caught
 * @returns {Exclude<GateNotice, 'signed-out'>} Why the call failed.
 */
export function failureReason(caught) {
  if (caught instanceof ApiError) {
    if (caught.status === 401) return 'rejected'
    if (caught.status === 503 && caught.detail === ADMIN_DISABLED_DETAIL) return 'disabled'
    if (caught.isNetworkError) return 'unreachable'
  }
  return 'failed'
}

/** @returns {string | null} The saved token, if any. */
function load() {
  try {
    return sessionStorage.getItem(ADMIN_STORAGE_KEY)
  } catch {
    return null
  }
}

export const useAdminSessionStore = defineStore('adminSession', () => {
  /** @type {import('vue').Ref<string | null>} */
  const token = ref(load())
  /** @type {import('vue').Ref<GateNotice | null>} */
  const notice = ref(null)

  /** @param {GateNotice} [reason] Why the session ended, shown on the gate. */
  function signOut(reason = 'signed-out') {
    token.value = null
    notice.value = reason
    sessionStorage.removeItem(ADMIN_STORAGE_KEY)
  }

  /**
   * Check a token against both admin APIs, then keep it for this tab.
   * @param {string} candidate Token typed at the gate.
   * @returns {Promise<boolean>} True when both services accept it.
   */
  async function signIn(candidate) {
    try {
      await Promise.all([getBookingSummary(candidate), listAdminEvents(candidate)])
    } catch (caught) {
      notice.value = failureReason(caught)
      return false
    }
    token.value = candidate
    notice.value = null
    sessionStorage.setItem(ADMIN_STORAGE_KEY, candidate)
    return true
  }

  /**
   * React to an admin API failure: a rejected token or a disabled admin API ends the session.
   * @param {unknown} caught
   * @returns {boolean} True when the error ended the session (the gate is shown instead).
   */
  function handle(caught) {
    const reason = failureReason(caught)
    if (reason !== 'rejected' && reason !== 'disabled') return false
    signOut(reason)
    return true
  }

  return { token, notice, signIn, signOut, handle }
})
