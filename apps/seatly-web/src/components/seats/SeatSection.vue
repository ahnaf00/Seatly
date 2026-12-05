<!-- Lay out a venue section, preserving its actual row labels and row lengths. -->
<script setup>
import SeatButton from './SeatButton.vue'

/** @typedef {import('@/types/seat.js').Seat} Seat */
/** @typedef {{ label: string, rows: { label: string, seats: Seat[] }[], columns: number }} Section */
defineProps({
  section: { type: /** @type {import('vue').PropType<Section>} */ (Object), required: true },
  selectedId: {
    type: /** @type {import('vue').PropType<number | null>} */ ([Number, null]),
    required: true,
  },
  focusId: {
    type: /** @type {import('vue').PropType<number | null>} */ ([Number, null]),
    required: true,
  },
  price: { type: String, required: true },
})
</script>

<template>
  <div class="seat-section" role="rowgroup" :aria-label="`Section ${section.label}`">
    <div role="row" class="seat-section__heading">
      <span role="columnheader" :aria-colspan="section.columns + 1"
        >Section {{ section.label }}</span
      >
    </div>
    <div
      v-for="row in section.rows"
      :key="row.label"
      class="seat-section__row"
      role="row"
      :style="{ '--columns': section.columns }"
    >
      <span role="rowheader" class="seat-section__label" :aria-label="`Row ${row.label}`">{{
        row.label
      }}</span>
      <SeatButton
        v-for="seat in row.seats"
        :key="seat.id"
        :seat="seat"
        :price="price"
        :tabbable="seat.id === focusId"
        :selected="seat.id === selectedId && seat.availability === 'AVAILABLE'"
      />
      <span aria-hidden="true" class="seat-section__label seat-section__label--end">{{
        row.label
      }}</span>
    </div>
  </div>
</template>

<style scoped>
.seat-section {
  width: max-content;
  min-width: 100%;
}
.seat-section__heading {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.7rem;
  margin-bottom: 0.85rem;
  color: var(--color-muted);
  font-size: 0.8rem;
  font-weight: 700;
  letter-spacing: 0.08em;
  text-transform: uppercase;
}
.seat-section__heading::before,
.seat-section__heading::after {
  content: '';
  width: 2rem;
  height: 1px;
  background: var(--color-border);
}
.seat-section__row {
  display: grid;
  grid-template-columns: minmax(2ch, auto) repeat(var(--columns), var(--seat-size)) minmax(
      2ch,
      auto
    );
  justify-content: center;
  align-items: center;
  gap: var(--seat-gap);
  margin-block: var(--seat-gap);
  text-align: center;
}
.seat-section__label {
  color: var(--color-muted);
  font: 600 0.8rem/1 monospace;
}
.seat-section__label--end {
  grid-column: -2;
}
</style>
