<!-- Sticky top plate (FR-WEB-09): wordmark and runtime environment badge, primary navigation,
     API reachability, this tab's booking count and the theme toggle. -->
<script setup>
import { computed } from 'vue'
import { useRoute } from 'vue-router'
import SeatlyMark from './SeatlyMark.vue'
import ThemeToggle from './ThemeToggle.vue'
import { useApiStatus } from '@/composables/useApiStatus.js'
import { useRuntimeConfig } from '@/composables/useRuntimeConfig.js'
import { useBookingSessionStore } from '@/stores/bookingSession.store.js'

const route = useRoute()
const { environment } = useRuntimeConfig()
const { status } = useApiStatus()
const sessions = useBookingSessionStore()

const bookingCount = computed(() => Object.keys(sessions.sessions).length)
const statusText = computed(
  () =>
    ({ checking: 'Checking API', reachable: 'API reachable', unreachable: 'API unreachable' })[
      status.value
    ],
)

/** @typedef {'events' | 'tickets' | 'admin'} Section */
/** @type {import('vue').ComputedRef<Section>} */
const section = computed(() => {
  const name = String(route.name ?? '')
  if (name === 'my-tickets') return 'tickets'
  if (name.startsWith('admin')) return 'admin'
  return 'events'
})
const links = /** @type {const} */ ([
  { key: 'events', to: '/', label: 'Events' },
  { key: 'tickets', to: '/my-tickets', label: 'My Tickets' },
  { key: 'admin', to: '/admin', label: 'Admin' },
])
</script>

<template>
  <header class="top-plate">
    <div class="container top-plate__inner">
      <div class="top-plate__brand">
        <RouterLink to="/" class="top-plate__wordmark" aria-label="Seatly home">
          <SeatlyMark />
          <span>Seatlyy</span>
        </RouterLink>
        <span
          v-if="environment"
          class="top-plate__env"
          :data-env="environment"
          :aria-label="`Environment: ${environment}`"
          >{{ environment }}</span
        >
      </div>

      <nav class="top-plate__nav" aria-label="Main navigation">
        <RouterLink
          v-for="link in links"
          :key="link.key"
          :to="link.to"
          class="top-plate__tab"
          :aria-current="section === link.key ? 'page' : undefined"
          >{{ link.label }}</RouterLink
        >
      </nav>

      <div class="top-plate__tools">
        <span class="top-plate__status" :data-status="status" role="status">
          <span class="top-plate__chip" aria-hidden="true"></span>
          <span class="top-plate__status-text">{{ statusText }}</span>
        </span>
        <RouterLink
          to="/my-tickets"
          class="top-plate__count"
          :aria-label="`${bookingCount} ${bookingCount === 1 ? 'booking' : 'bookings'} in this tab`"
        >
          <span>{{ bookingCount }}</span>
          <span aria-hidden="true">{{ bookingCount === 1 ? 'Booking' : 'Bookings' }}</span>
        </RouterLink>
        <ThemeToggle />
      </div>
    </div>
  </header>
</template>

<style scoped>
.top-plate {
  --focus: var(--lime);
  position: sticky;
  z-index: 40;
  top: 0;
  background: #111111;
  color: var(--cream);
  box-shadow: var(--chamfer);
}
.top-plate__inner {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  min-height: var(--header-height);
  padding-block: 0.625rem;
}
.top-plate__brand {
  display: flex;
  align-items: center;
  gap: 0.625rem;
}
.top-plate__wordmark {
  display: inline-flex;
  align-items: center;
  gap: 0.5625rem;
  padding: 0.125rem 0.25rem;
  border-radius: var(--radius);
  font: 400 1.375rem/1 var(--font-display);
  letter-spacing: 0.03em;
  text-transform: uppercase;
}
.top-plate__env {
  padding: 0.1875rem 0.5rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  box-shadow: var(--chamfer);
  font: 700 0.75rem/1.35 var(--font-mono);
  text-transform: uppercase;
}
.top-plate__env[data-env='dev'] {
  color: var(--lime);
  box-shadow: var(--chamfer-lime);
}
.top-plate__env[data-env='prod'] {
  color: var(--signal);
  box-shadow: var(--chamfer-signal);
}
.top-plate__nav {
  display: flex;
  gap: 0.25rem;
  padding: 0.1875rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  box-shadow: var(--chamfer);
}
.top-plate__tab {
  padding: 0.375rem 0.75rem;
  border-radius: var(--radius-sm);
  color: var(--cream-muted);
  font-size: 0.875rem;
  font-weight: 500;
  white-space: nowrap;
  transition:
    background-color var(--motion),
    color var(--motion);
}
.top-plate__tab:hover {
  color: var(--cream);
}
.top-plate__tab[aria-current='page'] {
  background: var(--lime);
  color: var(--on-lime);
  font-weight: 600;
}
.top-plate__tools {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.top-plate__status,
.top-plate__count {
  display: inline-flex;
  align-items: center;
  gap: 0.4375rem;
  min-height: 2.25rem;
  padding: 0.3125rem 0.625rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  box-shadow: var(--chamfer);
  font: 700 0.75rem/1.2 var(--font-mono);
  text-transform: uppercase;
}
.top-plate__status {
  color: var(--cream-muted);
}
.top-plate__status[data-status='reachable'] {
  color: var(--lime);
}
.top-plate__status[data-status='unreachable'] {
  color: var(--signal);
  box-shadow: var(--chamfer-signal);
}
.top-plate__chip {
  width: 0.4375rem;
  height: 0.4375rem;
  border-radius: var(--radius-sm);
  background: currentColor;
}
.top-plate__count:hover {
  box-shadow: var(--chamfer-strong);
}
@media (max-width: 45rem) {
  .top-plate__inner {
    gap: 0.5rem;
  }
  .top-plate__nav {
    order: 3;
    width: 100%;
  }
  .top-plate__tab {
    flex: 1;
    padding-inline: 0.375rem;
    text-align: center;
    font-size: 0.8125rem;
  }
  .top-plate__status-text {
    position: absolute;
    width: 1px;
    height: 1px;
    overflow: hidden;
    clip-path: inset(50%);
    white-space: nowrap;
  }
}
</style>
