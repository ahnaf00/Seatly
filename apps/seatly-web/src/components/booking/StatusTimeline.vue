<!-- Show the booking milestones and distinguish a terminal stop from future steps. -->
<script setup>
import { computed } from 'vue'
import { Check, Minus, X } from '@lucide/vue'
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
      <span class="timeline__marker">
        <Check v-if="index < completed" :size="14" aria-hidden="true" />
        <X v-else-if="stopped && index === completed" :size="14" aria-hidden="true" />
        <Minus v-else :size="12" aria-hidden="true" />
      </span>
      <span
        >{{ stage }}<small>{{ milestone(index) }}</small></span
      >
    </li>
  </ol>
</template>

<style scoped>
.timeline {
  list-style: none;
  padding: 0;
  margin: 1.25rem 0;
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
}
.timeline li {
  display: grid;
  justify-items: start;
  position: relative;
  gap: 0.55rem;
  font-weight: 650;
  font-size: 0.875rem;
  overflow-wrap: anywhere;
}
.timeline li:not(:last-child)::before {
  content: '';
  position: absolute;
  top: 0.75rem;
  left: 1.6rem;
  right: 0.25rem;
  border-top: 1px solid var(--color-border);
}
.timeline small {
  display: block;
  margin-top: 0.2rem;
  font-size: 0.78rem;
  font-weight: 450;
  color: var(--color-muted);
}
.timeline__marker {
  border: 1px solid var(--color-border);
  border-radius: 50%;
  width: 1.5rem;
  height: 1.5rem;
  display: grid;
  place-items: center;
}
[data-state='Complete'] .timeline__marker {
  color: var(--color-success);
  border-color: currentColor;
}
[data-state='Declined'] .timeline__marker,
[data-state='Hold expired'] .timeline__marker {
  color: var(--color-danger);
  border-color: currentColor;
}
@media (max-width: 32rem) {
  .timeline {
    grid-template-columns: 1fr 1fr;
    gap: 0.9rem;
  }
  .timeline li::before {
    display: none;
  }
}
</style>
