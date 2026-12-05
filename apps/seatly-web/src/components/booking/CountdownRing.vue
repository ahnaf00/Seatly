<!-- Present the hold deadline visually and announce only meaningful thresholds. -->
<script setup>
import { watch } from 'vue'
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
watch(
  [() => seconds.value === 0, () => props.expiresAt],
  ([expired]) => {
    if (expired) emit('expired')
  },
  { immediate: true },
)
</script>

<template>
  <div class="hold-clock" :data-tone="tone">
    <div class="hold-clock__dial">
      <svg aria-hidden="true" viewBox="0 0 48 48">
        <circle class="hold-clock__track" cx="24" cy="24" r="20" />
        <circle cx="24" cy="24" r="20" pathLength="1" :stroke-dasharray="`${fraction} 1`" />
      </svg>
      <span
        class="hold-clock__time"
        role="timer"
        aria-label="Hold time remaining"
        aria-live="off"
        >{{ clock }}</span
      >
    </div>
    <strong>Seat hold</strong>
    <span class="hold-clock__message" aria-live="polite" aria-atomic="true">{{
      announcement
    }}</span>
  </div>
</template>

<style scoped>
.hold-clock {
  display: flex;
  align-items: center;
  gap: 0.8rem;
  color: var(--color-text);
}
.hold-clock__dial {
  position: relative;
  inline-size: 4rem;
  flex: 0 0 4rem;
  display: grid;
  place-items: center;
}
.hold-clock svg {
  width: 100%;
  display: block;
  fill: none;
  stroke: var(--color-success);
  stroke-width: 2.4;
  transform: rotate(-90deg);
}
.hold-clock__track {
  stroke: var(--color-border);
}
.hold-clock[data-tone='warning'] svg {
  stroke: var(--color-accent);
}
.hold-clock[data-tone='urgent'] svg,
.hold-clock[data-tone='expired'] svg {
  stroke: var(--color-danger);
}
.hold-clock__time {
  position: absolute;
  font-size: 0.82rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
}
.hold-clock__message {
  position: absolute;
  width: 1px;
  height: 1px;
  padding: 0;
  overflow: hidden;
  clip-path: inset(50%);
  white-space: nowrap;
}
</style>
