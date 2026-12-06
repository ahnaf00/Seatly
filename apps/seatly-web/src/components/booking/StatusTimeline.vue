<!-- Show the booking milestones and distinguish a terminal stop from future steps. -->
<script setup>
import { computed } from 'vue'
/** @import { BookingStatus } from '@/types/booking.js' */
const props = defineProps({
  status: { type: /** @type {import('vue').PropType<BookingStatus>} */ (String), required: true },
  issued: { type: Boolean, default: false },
})
const stages = ['Seat held', 'Payment', 'Confirmed', 'Ticket issued']
const completed = computed(() =>
  props.issued ? stages.length : props.status === 'CONFIRMED' ? 3 : 1,
)
const stopped = computed(() => props.status === 'FAILED' || props.status === 'EXPIRED')
/** @param {number} index */
function milestone(index) {
  if (index < completed.value) return 'Complete'
  if (index === completed.value) {
    if (stopped.value) return props.status === 'FAILED' ? 'Declined' : 'Hold expired'
    return 'Pending'
  }
  return 'Upcoming'
}
</script>

<template>
  <ol class="timeline" aria-label="Booking progress">
    <li v-for="(stage, index) in stages" :key="stage" :data-state="milestone(index)">
      <span class="timeline__dot" aria-hidden="true"></span>
      <span class="timeline__stage">{{ stage }}</span>
      <small class="timeline__state">{{ milestone(index) }}</small>
    </li>
  </ol>
</template>

<style scoped>
.timeline {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 0.5rem;
  margin: 0;
  padding: 0;
  list-style: none;
}
.timeline li {
  position: relative;
  display: grid;
  gap: 0.25rem;
  padding-top: 1.125rem;
  font-size: 0.8125rem;
}
.timeline li::before {
  content: '';
  position: absolute;
  top: 0.3125rem;
  left: 0.75rem;
  right: -0.5rem;
  border-top: 2px solid var(--line);
}
.timeline li:last-child::before {
  display: none;
}
.timeline__dot {
  position: absolute;
  top: 0;
  left: 0;
  width: 0.625rem;
  height: 0.625rem;
  border-radius: var(--radius-sm);
  background: var(--plate-well);
  box-shadow: var(--chamfer-strong);
}
[data-state='Complete'] .timeline__dot {
  background: var(--lime);
  box-shadow: none;
}
[data-state='Pending'] .timeline__dot {
  background: var(--cream);
  box-shadow: none;
}
:is([data-state='Declined'], [data-state='Hold expired']) .timeline__dot {
  background: var(--signal);
  box-shadow: none;
}
.timeline__stage {
  color: var(--cream);
  font-weight: 600;
}
.timeline__state {
  color: var(--cream-muted);
  font-size: 0.75rem;
}
:is([data-state='Declined'], [data-state='Hold expired']) .timeline__state {
  color: var(--signal);
}
@media (max-width: 32rem) {
  .timeline {
    grid-template-columns: 1fr 1fr;
    row-gap: 0.875rem;
  }
  .timeline li::before {
    display: none;
  }
}
</style>
