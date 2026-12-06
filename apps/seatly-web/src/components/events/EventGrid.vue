<!-- Keeps the API's performance order while adapting the grid to the viewport. -->
<script setup>
import EventCard from './EventCard.vue'
/** @import { SeatlyEvent } from '@/types/event.js' */
/** @import { Availability } from '@/composables/useAvailability.js' */
defineProps({
  events: { type: /** @type {import('vue').PropType<SeatlyEvent[]>} */ (Array), required: true },
  availability: {
    type: /** @type {import('vue').PropType<Record<number, Availability>>} */ (Object),
    required: true,
  },
})
const emit = defineEmits({ visible: (/** @type {number} */ id) => Number.isSafeInteger(id) })
</script>
<template>
  <div class="event-grid">
    <EventCard
      v-for="event in events"
      :key="event.id"
      :event="event"
      :availability="availability[event.id] ?? null"
      @visible="emit('visible', event.id)"
    />
  </div>
</template>
<style scoped>
.event-grid {
  display: grid;
  grid-template-columns: 1fr;
  gap: 1rem;
}
@media (min-width: 45rem) {
  .event-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (min-width: 67.5rem) {
  .event-grid {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}
</style>
