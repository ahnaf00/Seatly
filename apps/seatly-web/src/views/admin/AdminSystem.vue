<!-- System status: live reachability of the public API and an authenticated check of both admin
     APIs, with measured latency; the runtime environment; and the platform tools that are planned
     but not built yet, labelled as such with no status of their own. -->
<script setup>
import { onMounted, reactive } from 'vue'
import { LogOut, RefreshCw } from '@lucide/vue'
import { getBookingSummary, listAdminEvents } from '@/api/admin.api.js'
import { describeError } from '@/api/errors.js'
import { probePublicApi } from '@/composables/useApiStatus.js'
import { useRuntimeConfig } from '@/composables/useRuntimeConfig.js'
import { useAdminSessionStore } from '@/stores/adminSession.store.js'

/** @typedef {{ state: 'checking' | 'ok' | 'failed', latencyMs: number | null, message: string }} Check */

const session = useAdminSessionStore()
const { environment } = useRuntimeConfig()

/** @type {{ public: Check, events: Check, bookings: Check }} */
const checks = reactive({
  public: { state: 'checking', latencyMs: null, message: '' },
  events: { state: 'checking', latencyMs: null, message: '' },
  bookings: { state: 'checking', latencyMs: null, message: '' },
})

/**
 * Time one authenticated call.
 * @param {Check} check
 * @param {(token: string) => Promise<unknown>} call
 */
async function timeAdmin(check, call) {
  const token = session.token
  if (!token) return
  const startedAt = performance.now()
  try {
    await call(token)
    Object.assign(check, {
      state: 'ok',
      latencyMs: Math.round(performance.now() - startedAt),
      message: '',
    })
  } catch (caught) {
    if (session.handle(caught)) return
    Object.assign(check, { state: 'failed', latencyMs: null, message: describeError(caught) })
  }
}

async function run() {
  for (const check of Object.values(checks)) Object.assign(check, { state: 'checking' })
  await Promise.all([
    probePublicApi().then((latencyMs) =>
      Object.assign(checks.public, {
        state: latencyMs === null ? 'failed' : 'ok',
        latencyMs,
        message: latencyMs === null ? 'No response from /api/events.' : '',
      }),
    ),
    timeAdmin(checks.events, (token) => listAdminEvents(token)),
    timeAdmin(checks.bookings, (token) => getBookingSummary(token)),
  ])
}
onMounted(run)

const cards = /** @type {const} */ ([
  {
    key: 'public',
    title: 'Public API',
    ok: 'Reachable',
    what: 'GET /api/events through the same origin',
  },
  {
    key: 'events',
    title: 'Admin API · events',
    ok: 'Authenticated',
    what: 'event-service: GET /api/admin/events',
  },
  {
    key: 'bookings',
    title: 'Admin API · bookings',
    ok: 'Authenticated',
    what: 'booking-service: GET /api/admin/bookings/summary',
  },
])

const planned = [
  {
    name: 'Grafana',
    where:
      'Dashboards for HTTP success and latency, readiness, pod restarts, PostgreSQL and Redis health, worker backlog and ticket age. Runs on the DEV VM, outside PROD.',
  },
  {
    name: 'Prometheus',
    where:
      'Scrapes each service’s private /metrics on port 8081: DEV directly, PROD through a monitored tunnel, with Alertmanager and synthetic probes.',
  },
  {
    name: 'Databricks',
    where:
      'Daily booking export to S3 and a Unity Catalog Volume; Asset Bundle jobs build the cleaned tables and an AI/BI dashboard.',
  },
]
</script>

<template>
  <div class="admin-page">
    <header class="admin-page__head">
      <div>
        <h1 tabindex="-1">System status</h1>
        <p class="admin-page__lede">Live checks from this browser, and the tools still to come.</p>
      </div>
      <div class="system__actions">
        <button type="button" class="btn btn--sm" @click="run">
          <RefreshCw :size="14" aria-hidden="true" /> Check again
        </button>
        <button type="button" class="btn btn--signal btn--sm" @click="session.signOut()">
          <LogOut :size="14" aria-hidden="true" /> Sign out
        </button>
      </div>
    </header>

    <div class="system__grid" aria-live="polite">
      <section
        v-for="card in cards"
        :key="card.key"
        class="plate plate-pad system__card"
        :data-check="card.key"
        :data-state="checks[card.key].state"
      >
        <div class="system__card-head">
          <h2 class="etch">{{ card.title }}</h2>
          <span
            class="tag"
            :class="{
              'tag--lime': checks[card.key].state === 'ok',
              'tag--signal': checks[card.key].state === 'failed',
            }"
            >{{
              checks[card.key].state === 'ok'
                ? card.ok
                : checks[card.key].state === 'failed'
                  ? 'Failing'
                  : 'Checking'
            }}</span
          >
        </div>
        <p class="etch system__value">
          {{
            checks[card.key].state === 'ok'
              ? `${checks[card.key].latencyMs} ms`
              : checks[card.key].state === 'failed'
                ? 'No answer'
                : '…'
          }}
        </p>
        <p class="muted system__what">{{ checks[card.key].message || card.what }}</p>
      </section>
      <section class="plate plate-pad system__card">
        <div class="system__card-head">
          <h2 class="etch">Environment</h2>
          <span class="tag">/config.json</span>
        </div>
        <p class="etch system__value system__value--plain">{{ environment ?? 'Unknown' }}</p>
        <p class="muted system__what">Set by SEATLY_ENVIRONMENT when the web container starts.</p>
      </section>
    </div>

    <h2 class="system__planned-heading">Planned platform tools</h2>
    <div class="system__grid">
      <section v-for="tool in planned" :key="tool.name" class="plate plate-pad system__card">
        <div class="system__card-head">
          <h3>{{ tool.name }}</h3>
          <span class="tag">Planned · Week 3</span>
        </div>
        <p class="muted system__what">{{ tool.where }}</p>
      </section>
    </div>
  </div>
</template>

<style scoped>
.system__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}
.system__grid {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 14rem), 1fr));
  gap: 0.875rem;
  margin-bottom: 1.5rem;
}
.system__card {
  display: grid;
  align-content: start;
  gap: 0.5rem;
}
.system__card-head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 0.5rem;
}
.system__card-head h2 {
  color: var(--cream);
  font-size: 0.75rem;
}
.system__card-head h3 {
  color: var(--cream);
  font-size: 1rem;
}
.system__value {
  color: var(--lime);
  font-size: 1.375rem;
}
[data-state='failed'] .system__value {
  color: var(--signal);
}
.system__value--plain {
  color: var(--cream);
}
.system__what {
  font-size: 0.8125rem;
}
.system__planned-heading {
  margin-bottom: 0.75rem;
}
</style>
