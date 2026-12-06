<!-- Coordinate seat selection, keyboard focus, and the shared seat-detail tooltip.
     In read-only mode (admin inspector) seats can be explored with the keyboard but not selected. -->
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
  readonly: { type: Boolean, default: false },
})
const emit = defineEmits({
  select: /** @param {number} id */ (id) => Number.isSafeInteger(id),
})
const STATE_NAMES = { AVAILABLE: 'Available', HELD: 'Held', SOLD: 'Sold' }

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
const tipText = computed(() => {
  const seat = tipSeat.value
  if (!seat) return ''
  const state = seat.availability === 'AVAILABLE' ? '' : ` · ${STATE_NAMES[seat.availability]}`
  return `${seatLabel(seat)}${state} · ${props.price}`
})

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
  if (!props.readonly && seat?.availability === 'AVAILABLE') emit('select', seat.id)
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
        :aria-label="readonly ? 'Seat map, read only' : 'Seat map'"
        :aria-readonly="readonly ? 'true' : undefined"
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
          :readonly="readonly"
          :price="price"
        />
      </div>
    </div>
    <SeatLegend :selectable="!readonly" />
    <p class="seat-map__hint mono">
      {{
        readonly
          ? 'Hover or focus a seat to inspect it. Arrow keys move between seats.'
          : 'Arrow keys move between seats · Enter or Space selects'
      }}
    </p>
    <div
      v-if="tip && tipSeat"
      role="tooltip"
      class="seat-map__tooltip"
      :style="{ '--x': tip.left + 'px', top: tip.top + 'px' }"
    >
      {{ tipText }}
    </div>
  </div>
</template>

<style scoped>
.seat-map {
  --seat-size: 2.125rem;
  --seat-gap: 0.375rem;
  position: relative;
  min-width: 0;
}
.seat-map__scroll {
  max-width: 100%;
  overflow-x: auto;
  overscroll-behavior-x: contain;
  padding-bottom: 0.5rem;
}
.seat-map__grid {
  display: grid;
  gap: 1.25rem;
  width: max-content;
  min-width: 100%;
}
.seat-map__hint {
  margin-top: 0.75rem;
  padding: 0.5625rem 0.75rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  box-shadow: var(--chamfer);
  color: var(--cream-muted);
  font-size: 0.75rem;
  text-transform: uppercase;
}
.seat-map__tooltip {
  position: absolute;
  z-index: 5;
  left: clamp(8.5rem, var(--x), calc(100% - 8.5rem));
  white-space: nowrap;
  padding: 0.3125rem 0.625rem;
  transform: translate(-50%, calc(-100% - 0.5rem));
  border-radius: var(--radius);
  background: #111111;
  color: var(--lime);
  box-shadow: var(--chamfer-lime);
  font: 700 0.75rem/1.4 var(--font-mono);
  text-align: center;
  text-transform: uppercase;
  pointer-events: none;
}
</style>
