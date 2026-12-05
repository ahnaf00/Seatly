<!-- Expose one numbered seat as a keyboard-inspectable grid cell. -->
<script setup>
import { Check, Clock3, X } from '@lucide/vue'
import { computed } from 'vue'
import { seatLabel } from '@/utils/seatLabel.js'

/** @typedef {import('@/types/seat.js').Seat} Seat */
const props = defineProps({
  seat: { type: /** @type {import('vue').PropType<Seat>} */ (Object), required: true },
  selected: Boolean,
  tabbable: Boolean,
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
  <div role="gridcell" :aria-selected="selected">
    <button
      type="button"
      class="seat-button"
      :data-state="state"
      :data-seat-id="seat.id"
      :aria-label="`${seatLabel(seat)}, ${state}, ${price}`"
      :aria-pressed="selected"
      :aria-disabled="seat.availability !== 'AVAILABLE'"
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
  border: 1px solid var(--color-seat-available);
  border-bottom-width: 3px;
  border-radius: 0.45rem 0.45rem 0.2rem 0.2rem;
  background: var(--color-surface);
  color: var(--color-text);
  font: inherit;
  font-size: 0.875rem;
  font-variant-numeric: tabular-nums;
  cursor: pointer;
  transition:
    box-shadow 180ms ease,
    transform 180ms ease,
    background 180ms ease;
}
.seat-button svg {
  width: 1rem;
  height: 1rem;
}
.seat-button:hover:not([aria-disabled='true']) {
  transform: translateY(-2px);
}
.seat-button:focus-visible {
  outline: 2px solid var(--color-text);
  outline-offset: 2px;
}
.seat-button[aria-disabled='true'] {
  cursor: default;
}
.seat-button[data-state='Held'] {
  border-color: var(--color-seat-held);
  background: repeating-linear-gradient(
    135deg,
    transparent 0 4px,
    color-mix(in srgb, var(--color-seat-held) 20%, transparent) 4px 6px
  );
}
.seat-button[data-state='Sold'] {
  border: 1px dashed var(--color-seat-sold);
}
.seat-button[data-state='Selected'] {
  background: var(--color-seat-selected, var(--color-accent));
  color: var(--color-on-accent);
  border-color: var(--color-focus);
  box-shadow: 0 0 0.7rem color-mix(in srgb, var(--color-accent) 35%, transparent);
}
@media (prefers-reduced-motion: reduce) {
  .seat-button {
    transition: none;
  }
  .seat-button:hover:not([aria-disabled='true']) {
    transform: none;
  }
}
</style>
