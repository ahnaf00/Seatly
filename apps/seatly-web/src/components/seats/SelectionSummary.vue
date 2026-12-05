<!-- Confirms which seat is selected and its price before the customer holds it. -->
<script setup>
import { Armchair } from '@lucide/vue'
import { seatLabel } from '@/utils/seatLabel.js'

/** @import { Seat } from '@/types/seat.js' */
defineProps({
  seat: { type: /** @type {import('vue').PropType<Seat | null>} */ (Object), default: null },
  price: { type: String, required: true },
})
</script>

<template>
  <section class="selection-summary" aria-live="polite" aria-labelledby="selection-heading">
    <h2 id="selection-heading">Your seat</h2>
    <div v-if="seat" class="selection-summary__seat">
      <Armchair :size="22" aria-hidden="true" />
      <span>{{ seatLabel(seat) }}</span>
      <strong>{{ price }}</strong>
    </div>
    <p v-else class="muted">
      Pick an available seat on the map. Use the arrow keys to move between seats.
    </p>
  </section>
</template>

<style scoped>
.selection-summary {
  display: grid;
  gap: var(--space-2);
}
.selection-summary h2 {
  font-size: clamp(1.4rem, 2.4vw, 1.8rem);
}
.selection-summary__seat {
  display: grid;
  grid-template-columns: auto 1fr auto;
  gap: 0.65rem;
  align-items: center;
  padding: 0.8rem 1rem;
  border: 1px solid var(--color-focus);
  border-radius: var(--radius-sm);
  background: color-mix(in srgb, var(--color-accent) 14%, transparent);
  animation: spotlight 220ms ease-out;
}
.selection-summary__seat svg {
  color: var(--color-focus);
}
.selection-summary__seat strong {
  font-family: var(--font-display);
  font-size: 1.15rem;
}
@keyframes spotlight {
  from {
    box-shadow: 0 0 0 0.4rem color-mix(in srgb, var(--color-accent) 35%, transparent);
  }
}
</style>
