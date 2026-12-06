<!-- Shows a plain-language failure with a retry action. -->
<script setup>
import { CircleAlert } from '@lucide/vue'

defineProps({
  message: { type: String, required: true },
  title: { type: String, default: 'Something went wrong' },
  action: { type: String, default: 'Try again' },
})
const emit = defineEmits({ retry: () => true })
</script>

<template>
  <div class="error-state plate plate-pad cut-signal" role="alert">
    <h2 class="error-state__title">
      <CircleAlert :size="18" aria-hidden="true" />
      {{ title }}
    </h2>
    <p class="muted">{{ message }}</p>
    <button type="button" class="btn btn--signal" @click="emit('retry')">{{ action }}</button>
  </div>
</template>

<style scoped>
.error-state {
  display: grid;
  gap: 0.625rem;
  justify-items: start;
  max-width: 34rem;
}
.error-state__title {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  color: var(--signal);
  font-size: 1.25rem;
}
.error-state__title svg {
  flex: none;
}
.error-state p {
  font-size: 0.875rem;
}
.error-state .btn {
  margin-top: 0.375rem;
}
</style>
