// Live seat availability plus the customer's single selected seat.
// Refreshes every 10 s and whenever the window regains focus, so held or sold seats appear quickly.
import { computed, onMounted, onScopeDispose, ref, watch } from 'vue'
import { getSeats } from '@/api/events.api.js'
import { usePolling } from './usePolling.js'
import { useRequest } from './useRequest.js'

/** @import { Seat } from '@/types/seat.js' */

export const SEAT_REFRESH_MS = 10_000

/**
 * @param {number} eventId
 * @returns {{
 *   seats: import('vue').ComputedRef<Seat[]>,
 *   loaded: import('vue').ComputedRef<boolean>,
 *   error: import('vue').Ref<string | null>,
 *   selectedId: import('vue').Ref<number | null>,
 *   selectedSeat: import('vue').ComputedRef<Seat | null>,
 *   lostSelection: import('vue').Ref<number>,
 *   select: (seatId: number) => void,
 *   clearSelection: () => void,
 *   refresh: () => Promise<void>,
 * }} Seat-map state and actions.
 */
export function useSeatMap(eventId) {
  const request = useRequest((signal) => getSeats(eventId, signal), { immediate: false })
  /** @type {import('vue').Ref<number | null>} */
  const selectedId = ref(null)
  // Increments each time a refresh shows the selected seat was taken by someone else.
  const lostSelection = ref(0)

  const seats = computed(() => request.data.value ?? [])
  const loaded = computed(() => request.data.value !== null)
  const selectedSeat = computed(
    () => seats.value.find((seat) => seat.id === selectedId.value) ?? null,
  )

  const polling = usePolling(async () => {
    await request.refresh()
    return SEAT_REFRESH_MS
  })

  watch(seats, (current) => {
    if (selectedId.value === null) return
    const seat = current.find((candidate) => candidate.id === selectedId.value)
    if (seat?.availability !== 'AVAILABLE') {
      selectedId.value = null
      lostSelection.value += 1
    }
  })

  /** @param {number} seatId */
  function select(seatId) {
    const seat = seats.value.find((candidate) => candidate.id === seatId)
    if (seat?.availability === 'AVAILABLE') selectedId.value = seatId
  }

  function clearSelection() {
    selectedId.value = null
  }

  onMounted(() => {
    polling.start()
    window.addEventListener('focus', polling.runNow)
  })
  onScopeDispose(() => window.removeEventListener('focus', polling.runNow))

  return {
    seats,
    loaded,
    error: request.error,
    selectedId,
    selectedSeat,
    lostSelection,
    select,
    clearSelection,
    refresh: request.refresh,
  }
}
