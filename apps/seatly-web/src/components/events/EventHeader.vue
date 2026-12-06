<!-- Identifies the selected performance, venue and local showtime on the seating page. -->
<script setup>
import { datetime } from '@/utils/datetime.js'
/** @import { SeatlyEvent } from '@/types/event.js' */
defineProps({
  event: { type: /** @type {import('vue').PropType<SeatlyEvent>} */ (Object), required: true },
  available: { type: /** @type {import('vue').PropType<number | null>} */ (Number), default: null },
  total: { type: /** @type {import('vue').PropType<number | null>} */ (Number), default: null },
})
</script>
<template>
  <header class="event-header">
    <div>
      <h1 tabindex="-1">{{ event.title }}</h1>
      <p class="event-header__meta">
        {{ event.venue.name }} · {{ event.venue.city }} ·
        <time class="etch" :datetime="event.starts_at">{{ datetime(event.starts_at) }}</time>
      </p>
    </div>
    <span v-if="available !== null && total !== null" class="tag tag--lime"
      >{{ available }} of {{ total }} available</span
    >
  </header>
</template>
<style scoped>
.event-header {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 0.75rem;
}
.event-header h1 {
  font-size: clamp(1.5rem, 3vw, 1.625rem);
  overflow-wrap: anywhere;
}
.event-header__meta {
  margin-top: 0.25rem;
  color: var(--ink-muted);
  font-size: 0.875rem;
}
.event-header__meta .etch {
  color: var(--ink);
  font-size: 0.8125rem;
}
</style>
