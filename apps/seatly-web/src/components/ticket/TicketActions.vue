<!-- Expose the same QR as a downloadable SVG and a pass-only print layout. -->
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
    <a class="btn btn--secondary" :href="url" :download="`${reference}.svg`"
      ><Download :size="15" aria-hidden="true" /> Download SVG</a
    >
    <button type="button" class="btn" @click="printTicket">
      <Printer :size="15" aria-hidden="true" /> Print pass
    </button>
  </div>
</template>

<style scoped>
.ticket-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem;
  margin-top: 0.875rem;
}
.ticket-actions .btn {
  flex: 1 1 10rem;
  --focus: var(--ink);
}
</style>
