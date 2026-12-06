<!-- Expose one numbered seat as a keyboard-inspectable grid cell. State is shown by shape and
     icon as well as colour: open square with the seat number, clock (held), cross (sold), tick. -->
<script setup>
import { Check, Clock3, X } from '@lucide/vue'
import { computed } from 'vue'
import { seatLabel } from '@/utils/seatLabel.js'

/** @typedef {import('@/types/seat.js').Seat} Seat */
const props = defineProps({
  seat: { type: /** @type {import('vue').PropType<Seat>} */ (Object), required: true },
  selected: Boolean,
  tabbable: Boolean,
  readonly: Boolean,
  price: { type: String, required: true },
})
const state = computed(() =>
  props.selected
    ? 'Selected'
    : {
        AVAILABLE: 'Available',
        HELD: 'Held',
        SOLD: 'Sold',
      }[props.seat.availability],
)
</script>

<template>
  <div role="gridcell" :aria-selected="readonly ? undefined : selected">
    <button
      type="button"
      class="seat-button"
      :data-state="state"
      :data-seat-id="seat.id"
      :aria-label="`${seatLabel(seat)}, ${state}, ${price}`"
      :aria-pressed="readonly ? undefined : selected"
      :aria-disabled="readonly || seat.availability !== 'AVAILABLE'"
      :tabindex="tabbable ? 0 : -1"
    >
      <Check v-if="selected" aria-hidden="true" />
      <Clock3 v-else-if="seat.availability === 'HELD'" aria-hidden="true" />
      <X v-else-if="seat.availability === 'SOLD'" aria-hidden="true" />
      <span v-else>{{ seat.seat_number }}</span>
    </button>
  </div>
</template>

<style scoped>
.seat-button {
  display: grid;
  place-items: center;
  width: var(--seat-size);
  height: var(--seat-size);
  padding: 0;
  border: 0;
  border-radius: var(--radius);
  background: var(--plate-well);
  color: var(--lime);
  box-shadow: inset 0 0 0 1px rgb(183 240 62 / 0.48);
  font: 700 0.75rem/1 var(--font-mono);
  font-variant-numeric: tabular-nums;
  cursor: pointer;
  transition:
    background-color 120ms ease,
    color 120ms ease,
    box-shadow 120ms ease;
}
.seat-button svg {
  width: 0.875rem;
  height: 0.875rem;
}
.seat-button:hover:not([aria-disabled='true'], [data-state='Selected']) {
  background: #1f2614;
  box-shadow: var(--chamfer-lime);
}
.seat-button:focus-visible {
  outline: 2px solid var(--cream);
  outline-offset: 2px;
}
.seat-button[aria-disabled='true'] {
  cursor: default;
}
.seat-button[data-state='Held'] {
  color: var(--cream-muted);
  box-shadow: none;
  outline: 1px dashed rgb(243 238 221 / 0.45);
  outline-offset: -1px;
}
.seat-button[data-state='Held']:focus-visible {
  outline: 2px solid var(--cream);
  outline-offset: 2px;
}
.seat-button[data-state='Sold'] {
  background: var(--signal-wash);
  color: var(--signal);
  box-shadow: inset 0 0 0 1px rgb(240 98 42 / 0.48);
}
.seat-button[data-state='Selected'] {
  background: var(--lime);
  color: var(--on-lime);
  box-shadow: var(--chamfer-lime);
}
</style>
