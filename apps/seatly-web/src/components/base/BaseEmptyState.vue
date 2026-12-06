<!-- A plate for "nothing here", "not found" and "not available in this tab" states. -->
<script setup>
defineProps({
  title: { type: String, required: true },
  message: { type: String, default: '' },
  headingLevel: { type: Number, default: 2 },
  tag: { type: String, default: '' },
  tone: {
    type: /** @type {import('vue').PropType<'neutral' | 'signal'>} */ (String),
    default: 'neutral',
  },
})
</script>

<template>
  <div class="empty-state plate plate-pad" :class="{ 'cut-signal': tone === 'signal' }">
    <span v-if="tag" class="tag" :class="{ 'tag--signal': tone === 'signal' }">{{ tag }}</span>
    <component :is="`h${headingLevel}`" tabindex="-1">{{ title }}</component>
    <p v-if="message" class="muted">{{ message }}</p>
    <div v-if="$slots.default" class="empty-state__actions"><slot /></div>
  </div>
</template>

<style scoped>
.empty-state {
  display: grid;
  gap: 0.625rem;
  justify-items: start;
  max-width: 34rem;
}
.empty-state :is(h1, h2, h3) {
  color: var(--cream);
  font-size: 1.375rem;
}
.empty-state p {
  font-size: 0.875rem;
}
.empty-state__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem;
  margin-top: 0.5rem;
}
</style>
