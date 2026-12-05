<!-- A calm, centred message for "nothing here" and "not available in this tab" states. -->
<script setup>
defineProps({
  title: { type: String, required: true },
  message: { type: String, default: '' },
  headingLevel: { type: Number, default: 2 },
})
</script>

<template>
  <div class="empty-state panel">
    <component :is="`h${headingLevel}`" tabindex="-1">{{ title }}</component>
    <p v-if="message" class="muted">{{ message }}</p>
    <div v-if="$slots.default" class="empty-state__actions"><slot /></div>
  </div>
</template>

<style scoped>
.empty-state {
  display: grid;
  gap: var(--space-3);
  justify-items: start;
  max-width: 40rem;
}
.empty-state :is(h1, h2) {
  font-size: clamp(1.6rem, 3vw, 2.3rem);
}
.empty-state__actions {
  display: flex;
  flex-wrap: wrap;
  gap: var(--space-2);
}
</style>
