// UI-only state: colour theme and the transient toast message. No API data lives here.
import { defineStore } from 'pinia'
import { ref } from 'vue'

const THEME_STORAGE_KEY = 'seatly.theme'
const TOAST_DURATION_MS = 4_000

/** @typedef {'light' | 'dark'} Theme */
/** @typedef {'info' | 'success' | 'danger'} ToastTone */
/**
 * @typedef {object} Toast
 * @property {number} id Changes for every notice, so repeated messages animate again.
 * @property {string} message
 * @property {ToastTone} tone
 */

/** @returns {Theme} Saved choice, otherwise the operating-system preference. */
function initialTheme() {
  const saved = localStorage.getItem(THEME_STORAGE_KEY)
  if (saved === 'light' || saved === 'dark') return saved
  return window.matchMedia?.('(prefers-color-scheme: dark)').matches ? 'dark' : 'light'
}

export const useUiStore = defineStore('ui', () => {
  /** @type {import('vue').Ref<Theme>} */
  const theme = ref(initialTheme())
  /** @type {import('vue').Ref<Toast | null>} */
  const toast = ref(null)
  /** @type {ReturnType<typeof setTimeout> | undefined} */
  let toastTimer
  let toastId = 0

  // Only an explicit choice sets data-theme; otherwise tokens.css follows prefers-color-scheme.
  if (localStorage.getItem(THEME_STORAGE_KEY)) document.documentElement.dataset.theme = theme.value

  function toggleTheme() {
    theme.value = theme.value === 'light' ? 'dark' : 'light'
    localStorage.setItem(THEME_STORAGE_KEY, theme.value)
    document.documentElement.dataset.theme = theme.value
  }

  /**
   * @param {string} message Short, plain-language notice.
   * @param {ToastTone} [tone] Visual emphasis; the text alone must carry the meaning.
   */
  function notify(message, tone = 'info') {
    toastId += 1
    toast.value = { id: toastId, message, tone }
    clearTimeout(toastTimer)
    toastTimer = setTimeout(() => (toast.value = null), TOAST_DURATION_MS)
  }

  return { theme, toast, toggleTheme, notify }
})
