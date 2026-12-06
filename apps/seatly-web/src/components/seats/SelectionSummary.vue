<!-- Confirms which seat is selected and its display-only price before the customer holds it. -->
<script setup>
import { seatLabel } from '@/utils/seatLabel.js'

/** @import { Seat } from '@/types/seat.js' */
defineProps({
  seat: { type: /** @type {import('vue').PropType<Seat | null>} */ (Object), default: null },
  price: { type: String, required: true },
})
const emit = defineEmits({ clear: () => true })
</script>

<template>
  <section class="selection-summary" aria-live="polite" aria-labelledby="selection-heading">
    <h2 id="selection-heading">Your seat</h2>
    <div v-if="seat" class="selection-summary__seat plate-well cut-signal">
      <div class="selection-summary__line">
        <span class="etch selection-summary__label">{{ seatLabel(seat) }}</span>
        <button type="button" class="btn btn--secondary btn--sm" @click="emit('clear')">
          Clear<span class="sr-only"> seat selection</span>
        </button>
      </div>
      <div class="selection-summary__line selection-summary__price">
        <span class="muted">Ticket price (display only)</span>
        <strong class="etch">{{ price }}</strong>
      </div>
    </div>
    <p v-else class="selection-summary__empty plate-well">
      Pick an available seat on the map. Use the arrow keys to move between seats.
    </p>
  </section>
</template>

<style scoped>
.selection-summary {
  display: grid;
  gap: 0.875rem;
}
.selection-summary h2 {
  color: var(--cream);
  font-size: 1.125rem;
}
.selection-summary__seat {
  display: grid;
  gap: 0.625rem;
  padding: 0.75rem 0.875rem;
}
.selection-summary__line {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 0.5rem;
}
.selection-summary__label {
  color: var(--lime);
  font-size: 0.875rem;
}
.selection-summary__price {
  padding-top: 0.625rem;
  border-top: 1px solid var(--line);
  font-size: 0.8125rem;
}
.selection-summary__price strong {
  font-size: 0.9375rem;
}
.selection-summary__empty {
  padding: 0.875rem;
  color: var(--cream-muted);
  font-size: 0.875rem;
}
</style>
