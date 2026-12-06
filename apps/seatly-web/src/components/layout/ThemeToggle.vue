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
    <Moon v-if="ui.theme === 'light'" :size="16" aria-hidden="true" />
    <Sun v-else :size="16" aria-hidden="true" />
  </button>
</template>
<style scoped>
.theme-toggle {
  display: grid;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  padding: 0;
  border: 0;
  border-radius: var(--radius);
  background: var(--plate-well);
  color: var(--cream);
  box-shadow: var(--chamfer);
}
.theme-toggle:hover {
  color: var(--lime);
  box-shadow: var(--chamfer-lime);
}
</style>
