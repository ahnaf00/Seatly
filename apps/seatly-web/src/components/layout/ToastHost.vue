<!-- Announces transient feedback outside the current route's focus order. -->
<script setup>
import { CircleAlert, CircleCheck, Info } from '@lucide/vue'
import { useUiStore } from '@/stores/ui.store.js'
const ui = useUiStore()
const icons = { info: Info, success: CircleCheck, danger: CircleAlert }
</script>
<template>
  <div class="toast-host" role="status" aria-live="polite" aria-atomic="true">
    <Transition name="toast">
      <p v-if="ui.toast" :key="ui.toast.id" class="toast" :data-tone="ui.toast.tone">
        <component :is="icons[ui.toast.tone]" :size="16" aria-hidden="true" />{{ ui.toast.message }}
      </p>
    </Transition>
  </div>
</template>
<style scoped>
.toast-host {
  position: fixed;
  z-index: 80;
  top: calc(var(--header-height) + 1.75rem);
  right: 1rem;
  display: flex;
  justify-content: flex-end;
  max-width: min(23.75rem, calc(100vw - 2rem));
  pointer-events: none;
}
.toast {
  display: flex;
  align-items: center;
  gap: 0.625rem;
  padding: 0.6875rem 0.875rem;
  border-left: 3px solid var(--cream-muted);
  border-radius: var(--radius);
  background: #111111;
  color: #f3eedd;
  box-shadow: var(--chamfer-strong);
  font-size: 0.875rem;
  pointer-events: auto;
}
.toast svg {
  flex: none;
}
.toast[data-tone='success'] {
  border-left-color: var(--lime);
}
.toast[data-tone='success'] svg {
  color: var(--lime);
}
.toast[data-tone='danger'] {
  border-left-color: var(--signal);
}
.toast[data-tone='danger'] svg {
  color: var(--signal);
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
  transform: translateY(-0.35rem);
}
</style>
