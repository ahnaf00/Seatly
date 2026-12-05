<!-- Translate backend booking states into a compact, labelled status indicator. -->
<script setup>
import { computed } from 'vue'
import { Check, Clock, OctagonX, TimerOff } from '@lucide/vue'
/** @import { BookingStatus } from '@/types/booking.js' */
const props = defineProps({
  status: { type: /** @type {import('vue').PropType<BookingStatus>} */ (String), required: true },
})
const states = {
  PENDING: { label: 'Pending', icon: Clock },
  CONFIRMED: { label: 'Confirmed', icon: Check },
  FAILED: { label: 'Failed', icon: OctagonX },
  EXPIRED: { label: 'Expired', icon: TimerOff },
}
const state = computed(() => states[props.status])
</script>

<template>
  <span class="booking-badge" :data-status="status">
    <component :is="state.icon" :size="15" aria-hidden="true" />{{ state.label }}
  </span>
</template>

<style scoped>
.booking-badge {
  display: inline-flex;
  gap: 0.4rem;
  align-items: center;
  padding: 0.3rem 0.65rem;
  border: 1px solid currentColor;
  border-radius: 2rem;
  color: var(--color-muted);
  font-size: 0.875rem;
  font-weight: 650;
}
.booking-badge[data-status='CONFIRMED'] {
  color: var(--color-success);
}
.booking-badge[data-status='FAILED'],
.booking-badge[data-status='EXPIRED'] {
  color: var(--color-danger);
}
</style>
