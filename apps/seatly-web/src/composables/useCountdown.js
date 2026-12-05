// Derive the local display from the server's absolute hold expiry.
import { computed, onMounted, onUnmounted, ref, toValue } from 'vue'

const SECOND_MS = 1_000
const MINUTE_SECONDS = 60
const HOLD_WARNING_SECONDS = 120
const HOLD_URGENT_SECONDS = 30
const DEFAULT_HOLD_SECONDS = 10 * MINUTE_SECONDS

/**
 * Track a hold against the wall clock, including after a backgrounded tab resumes.
 * @param {import('vue').MaybeRefOrGetter<string>} expiresAt Server expiry instant.
 * @param {import('vue').MaybeRefOrGetter<string | undefined>} [startedAt] Booking creation instant.
 * @returns {{seconds: import('vue').ComputedRef<number>, clock: import('vue').ComputedRef<string>, fraction: import('vue').ComputedRef<number>, tone: import('vue').ComputedRef<'normal' | 'warning' | 'urgent' | 'expired'>, announcement: import('vue').ComputedRef<string>}} Countdown display state.
 */
export function useCountdown(expiresAt, startedAt) {
  const now = ref(Date.now())
  const end = computed(() => Date.parse(toValue(expiresAt)))
  const seconds = computed(() =>
    Number.isFinite(end.value) ? Math.max(0, Math.ceil((end.value - now.value) / SECOND_MS)) : 0,
  )
  const fraction = computed(() => {
    const start = Date.parse(toValue(startedAt) ?? '')
    const duration = start < end.value ? (end.value - start) / SECOND_MS : DEFAULT_HOLD_SECONDS
    return Math.min(1, seconds.value / duration)
  })
  const clock = computed(() => {
    const minutes = String(Math.floor(seconds.value / MINUTE_SECONDS)).padStart(2, '0')
    const remainder = String(seconds.value % MINUTE_SECONDS).padStart(2, '0')
    return `${minutes}:${remainder}`
  })
  const tone = computed(() => {
    if (seconds.value === 0) return 'expired'
    if (seconds.value <= HOLD_URGENT_SECONDS) return 'urgent'
    if (seconds.value <= HOLD_WARNING_SECONDS) return 'warning'
    return 'normal'
  })
  const announcement = computed(
    () =>
      ({
        normal: '',
        warning: 'Two minutes or less remain on your hold.',
        urgent: 'Thirty seconds or less remain on your hold.',
        expired: 'The hold countdown has ended.',
      })[tone.value],
  )
  /** @type {number | undefined} */
  let timer
  function tick() {
    now.value = Date.now()
  }
  onMounted(() => {
    tick()
    timer = window.setInterval(tick, SECOND_MS)
    document.addEventListener('visibilitychange', tick)
  })
  onUnmounted(() => {
    window.clearInterval(timer)
    document.removeEventListener('visibilitychange', tick)
  })
  return { seconds, clock, fraction, tone, announcement }
}
