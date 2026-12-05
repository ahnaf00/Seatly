<!-- Keeps the API's performance order while adapting the ticket wall to the viewport. -->
<script setup>
import EventCard from './EventCard.vue'
/** @import { SeatlyEvent } from '@/types/event.js' */
defineProps({
  events: { type: /** @type {import('vue').PropType<SeatlyEvent[]>} */ (Array), required: true },
})
</script>
<template>
  <div class="event-grid">
    <EventCard v-for="event in events" :key="event.id" :event="event" />
  </div>
</template>
<style scoped>
.event-grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 17rem), 1fr));
  gap: clamp(1rem, 2vw, 1.6rem);
}
</style>
