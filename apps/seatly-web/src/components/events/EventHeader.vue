<!-- Identifies the selected performance, venue and local showtime on the seating page. -->
<script setup>
import { CalendarDays, MapPin } from '@lucide/vue'
import EventPoster from './EventPoster.vue'
import { datetime } from '@/utils/datetime.js'
/** @import { SeatlyEvent } from '@/types/event.js' */
defineProps({
  event: { type: /** @type {import('vue').PropType<SeatlyEvent>} */ (Object), required: true },
})
</script>
<template>
  <header class="event-header">
    <div class="event-header__poster"><EventPoster :event-id="event.id" /></div>
    <div>
      <h1 tabindex="-1">{{ event.title }}</h1>
      <div class="event-header__meta">
        <span
          ><MapPin :size="17" aria-hidden="true" />{{ event.venue.name }} ·
          {{ event.venue.city }}</span
        >
        <time :datetime="event.starts_at"
          ><CalendarDays :size="17" aria-hidden="true" />{{ datetime(event.starts_at) }}</time
        >
      </div>
    </div>
  </header>
</template>
<style scoped>
.event-header {
  display: flex;
  align-items: center;
  gap: clamp(1rem, 3vw, 2rem);
}
.event-header__poster {
  width: clamp(5rem, 11vw, 9rem);
  aspect-ratio: 1;
  flex: none;
  overflow: hidden;
  border-radius: var(--radius-sm);
}
.event-header__meta {
  display: flex;
  flex-wrap: wrap;
  gap: 0.35rem 1.2rem;
  margin-top: 0.7rem;
  color: var(--color-muted);
}
.event-header__meta span,
.event-header__meta time {
  display: inline-flex;
  gap: 0.4rem;
  align-items: center;
  font-size: 0.92rem;
}
.event-header__meta svg {
  flex: none;
}
@media (max-width: 35rem) {
  .event-header__poster {
    display: none;
  }
}
</style>
