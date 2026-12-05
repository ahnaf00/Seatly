<!-- Coordinate seat selection, keyboard focus, and the shared seat-detail tooltip. -->
<script setup>
import { computed, ref } from 'vue'
import { seatLabel } from '@/utils/seatLabel.js'
import { adjacentSeat, seatLayout } from './seatLayout.js'
import SeatLegend from './SeatLegend.vue'
import SeatSection from './SeatSection.vue'
import StageArc from './StageArc.vue'

/** @typedef {import('@/types/seat.js').Seat} Seat */
const props = defineProps({
  seats: { type: /** @type {import('vue').PropType<Seat[]>} */ (Array), required: true },
  selectedId: {
    type: /** @type {import('vue').PropType<number | null>} */ ([Number, null]),
    required: true,
  },
  price: { type: String, required: true },
})
const emit = defineEmits({
  select: /** @param {number} id */ (id) => Number.isSafeInteger(id),
})
/** @type {import('vue').Ref<HTMLElement | null>} */
const frame = ref(null)
/** @type {import('vue').Ref<number | null>} */
const lastFocus = ref(null)
/** @type {import('vue').Ref<{ id: number, left: number, top: number } | null>} */
const tip = ref(null)
const sections = computed(() => seatLayout(props.seats))
const rows = computed(() => sections.value.flatMap((section) => section.rows))
const byId = computed(() => new Map(props.seats.map((seat) => [seat.id, seat])))
const focusId = computed(() => {
  if (lastFocus.value !== null && byId.value.has(lastFocus.value)) return lastFocus.value
  if (props.selectedId !== null && byId.value.has(props.selectedId)) return props.selectedId
  const ordered = rows.value.flatMap((row) => row.seats)
  return ordered.find((seat) => seat.availability === 'AVAILABLE')?.id ?? ordered[0]?.id ?? null
})
const tipSeat = computed(() => tip.value && byId.value.get(tip.value.id))

/** @param {Event} event */
function buttonOf(event) {
  return event.target instanceof Element ? event.target.closest('button[data-seat-id]') : null
}

/** @param {Event} event */
function inspect(event) {
  const button = buttonOf(event)
  if (!(button instanceof HTMLButtonElement) || !frame.value) {
    tip.value = null
    return
  }
  const id = Number(button.dataset.seatId)
  if (event.type === 'focusin') lastFocus.value = id
  const cell = button.getBoundingClientRect()
  const bounds = frame.value.getBoundingClientRect()
  tip.value = { id, left: cell.left - bounds.left + cell.width / 2, top: cell.top - bounds.top }
}

/** @param {Seat | undefined} seat */
function select(seat) {
  if (seat?.availability === 'AVAILABLE') emit('select', seat.id)
}

/** @param {MouseEvent} event */
function click(event) {
  const button = buttonOf(event)
  if (button instanceof HTMLButtonElement) select(byId.value.get(Number(button.dataset.seatId)))
}

/** @param {KeyboardEvent} event */
function navigate(event) {
  const button = buttonOf(event)
  if (!(button instanceof HTMLButtonElement)) return
  const id = Number(button.dataset.seatId)
  if (event.key === 'Enter' || event.key === ' ') {
    event.preventDefault()
    select(byId.value.get(id))
    return
  }
  if (event.key === 'Escape') {
    tip.value = null
    return
  }
  const next = adjacentSeat(rows.value, id, event.key)
  if (!next) return
  event.preventDefault()
  lastFocus.value = next.id
  const target = frame.value?.querySelector(`button[data-seat-id="${next.id}"]`)
  if (target instanceof HTMLButtonElement) target.focus()
}
</script>

<template>
  <div ref="frame" class="seat-map">
    <StageArc />
    <div class="seat-map__scroll" @scroll="tip = null">
      <div
        class="seat-map__grid"
        role="grid"
        aria-label="Seat map"
        @keydown="navigate"
        @click="click"
        @focusin="inspect"
        @focusout="tip = null"
        @pointerover="inspect"
        @pointerleave="tip = null"
      >
        <SeatSection
          v-for="section in sections"
          :key="section.label"
          :section="section"
          :focus-id="focusId"
          :selected-id="selectedId"
          :price="price"
        />
      </div>
    </div>
    <SeatLegend />
    <div
      v-if="tip && tipSeat"
      role="tooltip"
      class="seat-map__tooltip"
      :style="{ '--x': tip.left + 'px', top: tip.top + 'px' }"
    >
      {{ seatLabel(tipSeat) }} · {{ price }}
    </div>
  </div>
</template>

<style scoped>
.seat-map {
  --seat-size: clamp(1.875rem, 4vw, 2.35rem);
  --seat-gap: clamp(0.28rem, 0.7vw, 0.58rem);
  position: relative;
  min-width: 0;
  padding: 1rem 0.6rem 0.65rem;
  border: 1px solid var(--color-border);
  border-radius: 1rem;
  background: var(--color-surface);
}
.seat-map__scroll {
  max-width: 100%;
  overflow-x: auto;
  overscroll-behavior-x: contain;
}
.seat-map__grid {
  display: grid;
  gap: 1.4rem;
  width: max-content;
  min-width: 100%;
  padding: 1.75rem 0.65rem 0.75rem;
  box-sizing: border-box;
}
.seat-map__tooltip {
  position: absolute;
  z-index: 2;
  left: clamp(6.75rem, var(--x), calc(100% - 6.75rem));
  width: 13rem;
  max-width: 90%;
  padding: 0.45rem 0.65rem;
  transform: translate(-50%, calc(-100% - 0.35rem));
  border-radius: 0.4rem;
  background: var(--color-text);
  color: var(--color-surface);
  text-align: center;
  font-size: 0.8rem;
  line-height: 1.4;
  pointer-events: none;
}
</style>
