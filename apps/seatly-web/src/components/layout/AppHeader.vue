<!-- Sticky navigation with the Seatly mark, catalogue link and appearance setting. -->
<script setup>
import { Ticket } from '@lucide/vue'
import ThemeToggle from './ThemeToggle.vue'
</script>
<template>
  <header class="app-header">
    <div class="container app-header__inner">
      <RouterLink to="/" class="app-header__brand" aria-label="Seatly home">
        <Ticket aria-hidden="true" :size="29" :stroke-width="2.1" />
        <span>Seatly</span>
      </RouterLink>
      <nav aria-label="Main navigation">
        <RouterLink to="/" class="app-header__link">Events</RouterLink>
      </nav>
      <ThemeToggle />
    </div>
  </header>
</template>
<style scoped>
.app-header {
  position: sticky;
  z-index: 10;
  top: 0;
  border-bottom: 1px solid #49444c;
  background: var(--color-ink);
  color: var(--color-ink-text);
}
.app-header :focus-visible {
  outline-color: var(--color-accent);
}
.app-header__inner {
  display: flex;
  align-items: center;
  gap: clamp(1.5rem, 4vw, 3.2rem);
  min-height: 4.3rem;
}
.app-header__brand {
  display: inline-flex;
  align-items: center;
  gap: 0.48rem;
  text-decoration: none;
}
.app-header__brand svg {
  color: var(--color-accent);
  transform: rotate(-15deg);
}
.app-header__brand span {
  font: 600 1.85rem/1 var(--font-display);
  letter-spacing: -0.065em;
}
.app-header__inner nav {
  display: flex;
  align-self: stretch;
  margin-right: auto;
}
.app-header__link {
  display: inline-flex;
  align-items: center;
  position: relative;
  font-weight: 650;
  font-size: 0.94rem;
  text-decoration: none;
}
.app-header__link.router-link-exact-active::after {
  content: '';
  position: absolute;
  bottom: 0;
  left: 0;
  right: 0;
  height: 3px;
  background: var(--color-accent);
}
</style>
