<!-- Lay out a venue section, preserving its actual row labels and row lengths. -->
<script setup>
import SeatButton from './SeatButton.vue'

/** @typedef {import('@/types/seat.js').Seat} Seat */
/** @typedef {{ label: string, rows: { label: string, seats: Seat[] }[], columns: number }} Section */
const props = defineProps({
  section: { type: /** @type {import('vue').PropType<Section>} */ (Object), required: true },
  selectedId: {
    type: /** @type {import('vue').PropType<number | null>} */ ([Number, null]),
    required: true,
  },
  focusId: {
    type: /** @type {import('vue').PropType<number | null>} */ ([Number, null]),
    required: true,
  },
  readonly: Boolean,
  price: { type: String, required: true },
})
const seatCount = () => props.section.rows.reduce((sum, row) => sum + row.seats.length, 0)
</script>

<template>
  <div class="seat-section" role="rowgroup" :aria-label="`Section ${section.label}`">
    <div role="row" class="seat-section__heading">
      <span role="columnheader" :aria-colspan="section.columns + 1"
        >Section {{ section.label }}
        <span class="seat-section__count" aria-hidden="true">{{ seatCount() }} seats</span></span
      >
    </div>
    <div
      v-for="row in section.rows"
      :key="row.label"
      class="seat-section__row"
      role="row"
      :style="{ '--columns': section.columns }"
    >
      <span role="rowheader" class="seat-section__label" :aria-label="`Row ${row.label}`"
        >R{{ row.label }}</span
      >
      <SeatButton
        v-for="seat in row.seats"
        :key="seat.id"
        :seat="seat"
        :price="price"
        :readonly="readonly"
        :tabbable="seat.id === focusId"
        :selected="!readonly && seat.id === selectedId && seat.availability === 'AVAILABLE'"
      />
      <span aria-hidden="true" class="seat-section__label seat-section__label--end"
        >R{{ row.label }}</span
      >
    </div>
  </div>
</template>

<style scoped>
.seat-section {
  width: max-content;
  min-width: 100%;
}
.seat-section__heading {
  margin-bottom: 0.625rem;
  padding-bottom: 0.375rem;
  border-bottom: 1px solid var(--line);
  font: 700 0.75rem/1.3 var(--font-mono);
  text-transform: uppercase;
}
.seat-section__heading > span {
  display: flex;
  justify-content: space-between;
  gap: 1rem;
}
.seat-section__count {
  color: var(--cream-muted);
}
.seat-section__row {
  display: grid;
  grid-template-columns: 1.75rem repeat(var(--columns), var(--seat-size)) 1.75rem;
  justify-content: space-between;
  align-items: center;
  gap: var(--seat-gap);
  margin-block: var(--seat-gap);
}
.seat-section__label {
  color: var(--cream-muted);
  font: 700 0.75rem/1 var(--font-mono);
  text-align: center;
}
.seat-section__label--end {
  grid-column: -2;
}
</style>
