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

/**
 * One key per page. The admin area keeps its shell (sidebar and session) across its modules,
 * and moves focus itself; every other route is a fresh page.
 * @param {import('vue-router').RouteLocationNormalizedLoaded} route
 * @returns {string} Transition key.
 */
function pageKey(route) {
  return route.path === '/admin' || route.path.startsWith('/admin/') ? '/admin' : route.fullPath
}
</script>

<template>
  <a href="#main" class="skip-link">Skip to content</a>
  <AppHeader />
  <main id="main" tabindex="-1">
    <RouterView v-slot="{ Component, route }">
      <Transition name="page" mode="out-in" @after-enter="focusHeading">
        <component :is="Component" :key="pageKey(route)" />
      </Transition>
    </RouterView>
  </main>
  <AppFooter />
  <ToastHost />
</template>

<style>
.skip-link {
  position: absolute;
  z-index: 90;
  top: 0.5rem;
  left: 0.5rem;
  padding: 0.6rem 1rem;
  border-radius: var(--radius);
  background: var(--lime);
  color: var(--on-lime);
  font: 700 0.8125rem/1.2 var(--font-mono);
  text-transform: uppercase;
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
    opacity var(--motion) ease,
    transform var(--motion) ease;
}
.page-enter-from {
  opacity: 0;
  transform: translateY(0.375rem);
}
.page-leave-to {
  opacity: 0;
}
</style>
