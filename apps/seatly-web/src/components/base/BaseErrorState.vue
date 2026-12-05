<!-- Shows a plain-language failure with a retry action. -->
<script setup>
import { CircleAlert } from '@lucide/vue'

defineProps({ message: { type: String, required: true } })
const emit = defineEmits({ retry: () => true })
</script>

<template>
  <div class="error-state panel" role="alert">
    <p class="error-state__message">
      <CircleAlert :size="20" aria-hidden="true" />
      {{ message }}
    </p>
    <button type="button" class="button button--secondary" @click="emit('retry')">Try again</button>
  </div>
</template>

<style scoped>
.error-state {
  display: grid;
  gap: var(--space-3);
  justify-items: start;
}
.error-state__message {
  display: flex;
  gap: 0.6rem;
  align-items: flex-start;
}
.error-state__message svg {
  flex: none;
  color: var(--color-danger);
  margin-top: 0.15rem;
}
</style>
