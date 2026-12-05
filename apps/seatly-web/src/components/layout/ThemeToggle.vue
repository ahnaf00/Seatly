<!-- Switches the local appearance preference with an explicit accessible action name. -->
<script setup>
import { Moon, Sun } from '@lucide/vue'
import { useUiStore } from '@/stores/ui.store.js'
const ui = useUiStore()
</script>
<template>
  <button
    class="theme-toggle"
    type="button"
    :aria-label="ui.theme === 'light' ? 'Switch to dark theme' : 'Switch to light theme'"
    :title="ui.theme === 'light' ? 'Switch to dark theme' : 'Switch to light theme'"
    @click="ui.toggleTheme()"
  >
    <Moon v-if="ui.theme === 'light'" :size="18" aria-hidden="true" />
    <Sun v-else :size="18" aria-hidden="true" />
  </button>
</template>
<style scoped>
.theme-toggle {
  display: grid;
  place-items: center;
  width: 2.75rem;
  height: 2.75rem;
  padding: 0;
  border: 1px solid #736b78;
  border-radius: 50%;
  background: transparent;
  color: var(--color-ink-text);
}
.theme-toggle:hover {
  border-color: var(--color-accent);
  color: var(--color-accent);
}
.theme-toggle:focus-visible {
  outline-color: var(--color-accent);
}
</style>
