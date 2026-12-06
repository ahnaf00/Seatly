<!-- Translate backend booking states into a compact, labelled status tag (icon and text). -->
<script setup>
import { computed } from 'vue'
import { Check, Clock, OctagonX, TimerOff } from '@lucide/vue'
/** @import { BookingStatus } from '@/types/booking.js' */
const props = defineProps({
  status: { type: /** @type {import('vue').PropType<BookingStatus>} */ (String), required: true },
})
const states = {
  PENDING: { label: 'Pending', icon: Clock, tone: '' },
  CONFIRMED: { label: 'Confirmed', icon: Check, tone: 'tag--lime' },
  FAILED: { label: 'Failed', icon: OctagonX, tone: 'tag--signal' },
  EXPIRED: { label: 'Expired', icon: TimerOff, tone: 'tag--signal' },
}
const state = computed(() => states[props.status])
</script>

<template>
  <span class="tag" :class="state.tone" :data-status="status">
    <component :is="state.icon" :size="13" aria-hidden="true" />{{ state.label }}
  </span>
</template>
