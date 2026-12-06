<!-- Explain the shapes as well as the colours used by the seating plan. -->
<script setup>
import { Check, Clock3, Square, X } from '@lucide/vue'
defineProps({ selectable: { type: Boolean, default: true } })
</script>

<template>
  <ul class="seat-legend" aria-label="Seat availability key">
    <li>
      <i class="seat-legend__swatch" aria-hidden="true"><Square /></i> Available
    </li>
    <li>
      <i class="seat-legend__swatch seat-legend__swatch--held" aria-hidden="true"><Clock3 /></i>
      Held
    </li>
    <li>
      <i class="seat-legend__swatch seat-legend__swatch--sold" aria-hidden="true"><X /></i> Sold
    </li>
    <li v-if="selectable">
      <i class="seat-legend__swatch seat-legend__swatch--selected" aria-hidden="true"><Check /></i>
      Selected
    </li>
  </ul>
</template>

<style scoped>
.seat-legend {
  display: flex;
  flex-wrap: wrap;
  gap: 0.875rem;
  margin: 1rem 0 0;
  padding: 0.875rem 0 0;
  border-top: 1px solid var(--line);
  list-style: none;
}
.seat-legend li {
  display: inline-flex;
  align-items: center;
  gap: 0.4375rem;
  color: var(--cream-muted);
  font-size: 0.8125rem;
}
.seat-legend__swatch {
  display: grid;
  place-items: center;
  width: 1.25rem;
  height: 1.25rem;
  border-radius: var(--radius-sm);
  background: var(--plate-well);
  color: var(--lime);
  box-shadow: inset 0 0 0 1px rgb(183 240 62 / 0.48);
}
.seat-legend__swatch svg {
  width: 0.75rem;
  height: 0.75rem;
}
.seat-legend__swatch--held {
  color: var(--cream-muted);
  box-shadow: none;
  outline: 1px dashed rgb(243 238 221 / 0.45);
  outline-offset: -1px;
}
.seat-legend__swatch--sold {
  background: var(--signal-wash);
  color: var(--signal);
  box-shadow: inset 0 0 0 1px rgb(240 98 42 / 0.55);
}
.seat-legend__swatch--selected {
  background: var(--lime);
  color: var(--on-lime);
}
</style>
