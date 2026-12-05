<!-- Explain the shapes as well as the colours used by the seating plan. -->
<script setup>
import { Check, Clock3, X } from '@lucide/vue'
</script>

<template>
  <ul class="seat-legend" aria-label="Seat availability key">
    <li><i class="seat-legend__swatch" aria-hidden="true"></i> Available</li>
    <li>
      <i class="seat-legend__swatch seat-legend__swatch--held" aria-hidden="true"><Clock3 /></i>
      Held
    </li>
    <li>
      <i class="seat-legend__swatch seat-legend__swatch--sold" aria-hidden="true"><X /></i> Sold
    </li>
    <li>
      <i class="seat-legend__swatch seat-legend__swatch--selected" aria-hidden="true"><Check /></i>
      Selected
    </li>
  </ul>
</template>

<style scoped>
.seat-legend {
  display: flex;
  flex-wrap: wrap;
  justify-content: center;
  gap: 0.6rem 1.2rem;
  margin: 0;
  padding: 1rem 0.4rem 0.6rem;
  list-style: none;
}
.seat-legend li {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  color: var(--color-muted);
  font-size: 0.875rem;
}
.seat-legend__swatch {
  display: grid;
  place-items: center;
  width: 1rem;
  height: 1rem;
  border: 1px solid var(--color-seat-available);
  border-bottom-width: 3px;
  border-radius: 0.22rem 0.22rem 0.1rem 0.1rem;
}
.seat-legend__swatch svg {
  width: 0.7rem;
  height: 0.7rem;
}
.seat-legend__swatch--held {
  border-color: var(--color-seat-held);
  color: var(--color-text);
}
.seat-legend__swatch--sold {
  border: 1px dashed var(--color-seat-sold);
  color: var(--color-text);
}
.seat-legend__swatch--selected {
  border-color: var(--color-focus);
  background: var(--color-seat-selected, var(--color-accent));
  color: var(--color-on-accent);
}
</style>
