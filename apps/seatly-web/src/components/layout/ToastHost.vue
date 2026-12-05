<!-- Announces transient feedback outside the current route's focus order. -->
<script setup>
import { Info } from '@lucide/vue'
import { useUiStore } from '@/stores/ui.store.js'
const ui = useUiStore()
</script>
<template>
  <div class="toast-host" role="status" aria-live="polite" aria-atomic="true">
    <Transition name="toast">
      <p v-if="ui.toast" :key="ui.toast" class="toast-host__message">
        <Info :size="19" aria-hidden="true" />{{ ui.toast }}
      </p>
    </Transition>
  </div>
</template>
<style scoped>
.toast-host {
  position: fixed;
  z-index: 20;
  bottom: 1.25rem;
  inset-inline: 1rem;
  display: flex;
  justify-content: center;
  pointer-events: none;
}
.toast-host__message {
  display: inline-flex;
  gap: 0.6rem;
  align-items: center;
  padding: 0.8rem 1.15rem;
  color: #fffaf1;
  background: #29262e;
  border: 1px solid #867b8a;
  border-radius: var(--radius);
  box-shadow: var(--shadow);
}
.toast-host__message svg {
  flex: none;
  color: var(--color-accent);
}
.toast-enter-active,
.toast-leave-active {
  transition:
    opacity var(--motion),
    transform var(--motion);
}
.toast-enter-from,
.toast-leave-to {
  opacity: 0;
  transform: translateY(0.35rem);
}
</style>
