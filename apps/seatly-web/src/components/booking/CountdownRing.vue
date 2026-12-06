<!-- Hold timer: MM:SS and a draining bar that turns to the signal colour at 2:00 and 0:30.
     Only the 2-minute, 30-second and expiry thresholds are announced to screen readers. -->
<script setup>
import { computed, watch } from 'vue'
import { useCountdown } from '@/composables/useCountdown.js'

const props = defineProps({
  expiresAt: { type: String, required: true },
  startedAt: { type: String, default: undefined },
})
const emit = defineEmits({ expired: () => true })
const { seconds, clock, fraction, tone, announcement } = useCountdown(
  () => props.expiresAt,
  () => props.startedAt,
)
const width = computed(() => `${(fraction.value * 100).toFixed(1)}%`)
watch(
  [() => seconds.value === 0, () => props.expiresAt],
  ([expired]) => {
    if (expired) emit('expired')
  },
  { immediate: true },
)
</script>

<template>
  <div class="hold-clock plate-well" :data-tone="tone">
    <div class="hold-clock__line">
      <span class="hold-clock__label">Seat hold</span>
      <span
        class="etch hold-clock__time"
        role="timer"
        aria-label="Hold time remaining"
        aria-live="off"
        >{{ clock }}</span
      >
    </div>
    <div class="meter" aria-hidden="true">
      <div
        class="meter__fill"
        :class="{ 'meter__fill--signal': tone !== 'normal' }"
        :style="{ width }"
      />
    </div>
    <span class="sr-only" aria-live="polite" aria-atomic="true">{{ announcement }}</span>
  </div>
</template>

<style scoped>
.hold-clock {
  display: grid;
  gap: 0.5rem;
  padding: 0.75rem 0.875rem;
}
.hold-clock[data-tone='warning'],
.hold-clock[data-tone='urgent'],
.hold-clock[data-tone='expired'] {
  box-shadow: var(--chamfer-signal);
}
.hold-clock__line {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 0.75rem;
}
.hold-clock__label {
  color: var(--cream-muted);
  font-size: 0.8125rem;
}
.hold-clock__time {
  color: var(--lime);
  font-size: 1rem;
}
.hold-clock:not([data-tone='normal']) .hold-clock__time {
  color: var(--signal);
}
</style>
