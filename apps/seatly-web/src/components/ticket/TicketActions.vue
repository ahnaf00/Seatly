<!-- Expose the same QR as a downloadable SVG and a ticket-only print layout. -->
<script setup>
import { Download, Printer } from '@lucide/vue'
defineProps({
  url: { type: String, required: true },
  reference: { type: String, required: true },
})
function printTicket() {
  window.print()
}
</script>

<template>
  <div class="ticket-actions">
    <a :href="url" :download="`${reference}.svg`"
      ><Download :size="17" aria-hidden="true" /> Download SVG</a
    >
    <button type="button" @click="printTicket">
      <Printer :size="17" aria-hidden="true" /> Print
    </button>
  </div>
</template>

<style scoped>
.ticket-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.65rem;
  margin: 1rem 0;
}
.ticket-actions :is(a, button) {
  display: inline-flex;
  min-height: 2.75rem;
  gap: 0.5rem;
  align-items: center;
  justify-content: center;
  padding: 0.55rem 1rem;
  color: var(--color-text);
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: 0.5rem;
  font: inherit;
  font-weight: 650;
  text-decoration: none;
  cursor: pointer;
}
.ticket-actions :is(a, button):hover {
  border-color: currentColor;
}
</style>
