<!-- Admin Control Center shell (FR-ADM-07): the token gate until signed in, then a sidebar
     (sub-tabs on small screens) around the four modules. RouterLink marks the current module
     with aria-current="page". -->
<script setup>
import { nextTick, watch } from 'vue'
import { useRoute } from 'vue-router'
import { LogOut } from '@lucide/vue'
import AdminGate from '@/components/admin/AdminGate.vue'
import { useAdminSessionStore } from '@/stores/adminSession.store.js'

const session = useAdminSessionStore()
const route = useRoute()

// Moving between modules, or signing in or out, announces the new heading to screen readers.
watch([() => route.name, () => session.token], async () => {
  await nextTick()
  const heading = document.querySelector('main h1')
  if (heading instanceof HTMLElement) heading.focus({ preventScroll: true })
})
const links = [
  { to: { name: 'admin-overview' }, label: 'Overview' },
  { to: { name: 'admin-events' }, label: 'Events & inventory' },
  { to: { name: 'admin-bookings' }, label: 'Bookings' },
  { to: { name: 'admin-system' }, label: 'System' },
]
</script>

<template>
  <section class="band band--alt band--fill">
    <div class="container band__inner">
      <AdminGate v-if="!session.token" />
      <div v-else class="admin-shell">
        <aside class="admin-shell__aside" aria-label="Admin sections">
          <nav class="plate admin-nav" aria-label="Admin">
            <RouterLink
              v-for="link in links"
              :key="link.label"
              :to="link.to"
              class="admin-nav__link"
              >{{ link.label }}</RouterLink
            >
            <button
              type="button"
              class="admin-nav__link admin-nav__signout"
              @click="session.signOut()"
            >
              <LogOut :size="14" aria-hidden="true" /> Sign out
            </button>
          </nav>
        </aside>
        <div class="admin-shell__main">
          <RouterView />
        </div>
      </div>
    </div>
  </section>
</template>

<style scoped>
.admin-shell {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 1.25rem;
  align-items: start;
}
.admin-shell__aside {
  min-width: 0;
}
@media (min-width: 51.25rem) {
  .admin-shell {
    grid-template-columns: 14rem minmax(0, 1fr);
  }
  .admin-shell__aside {
    position: sticky;
    top: calc(var(--header-height) + 1rem);
  }
}
.admin-shell__main {
  min-width: 0;
}
.admin-nav {
  display: flex;
  gap: 0.25rem;
  padding: 0.375rem;
  overflow-x: auto;
}
@media (min-width: 51.25rem) {
  .admin-nav {
    flex-direction: column;
  }
}
.admin-nav__link {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.5625rem 0.75rem;
  border: 0;
  border-radius: var(--radius-sm);
  background: transparent;
  color: var(--cream-muted);
  font-size: 0.875rem;
  font-weight: 500;
  text-align: left;
  white-space: nowrap;
}
.admin-nav__link:hover {
  background: var(--plate-well);
  color: var(--cream);
}
.admin-nav__link[aria-current='page'] {
  background: var(--lime);
  color: var(--on-lime);
  font-weight: 600;
}
.admin-nav__signout {
  color: var(--signal);
}
@media (min-width: 51.25rem) {
  .admin-nav__signout {
    margin-top: 0.5rem;
    border-top: 1px solid var(--line);
    border-radius: 0 0 var(--radius-sm) var(--radius-sm);
    padding-top: 0.75rem;
  }
}
</style>
