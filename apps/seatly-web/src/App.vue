<!-- Application shell: skip link, header, routed page with a short transition, footer, toasts. -->
<script setup>
import AppHeader from '@/components/layout/AppHeader.vue'
import AppFooter from '@/components/layout/AppFooter.vue'
import ToastHost from '@/components/layout/ToastHost.vue'

// After each page change, move focus to the new heading so screen readers announce the page.
// The first page is skipped: on initial load the browser already starts at the top.
let initialPage = true
function focusHeading() {
  if (initialPage) {
    initialPage = false
    return
  }
  const target = document.querySelector('main h1') ?? document.querySelector('main')
  if (target instanceof HTMLElement) target.focus({ preventScroll: true })
}
</script>

<template>
  <a href="#main" class="skip-link">Skip to content</a>
  <AppHeader />
  <main id="main" tabindex="-1">
    <RouterView v-slot="{ Component, route }">
      <Transition name="page" mode="out-in" @after-enter="focusHeading">
        <component :is="Component" :key="route.fullPath" />
      </Transition>
    </RouterView>
  </main>
  <AppFooter />
  <ToastHost />
</template>

<style>
.skip-link {
  position: absolute;
  z-index: 30;
  top: 0.5rem;
  left: 0.5rem;
  padding: 0.6rem 1rem;
  border-radius: var(--radius-sm);
  background: var(--color-accent);
  color: var(--color-on-accent);
  font-weight: 700;
  transform: translateY(-200%);
}
.skip-link:focus {
  transform: none;
}
main:focus {
  outline: none;
}
.page-enter-active,
.page-leave-active {
  transition:
    opacity 180ms ease,
    transform 180ms ease;
}
.page-enter-from {
  opacity: 0;
  transform: translateY(0.5rem);
}
.page-leave-to {
  opacity: 0;
}
</style>
