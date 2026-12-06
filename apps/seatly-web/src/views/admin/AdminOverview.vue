<!-- Admin overview: KPIs from FR-ADM-02 (events and seat counts) and FR-ADM-05 (booking summary),
     and per-event occupancy as plain CSS bars. Every number comes from the API. -->
<script setup>
import { computed } from 'vue'
import { RefreshCw } from '@lucide/vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import { getBookingSummary, listAdminEvents } from '@/api/admin.api.js'
import { useAdminRequest } from '@/composables/useAdminRequest.js'
import { money } from '@/utils/money.js'

const events = useAdminRequest((token, signal) => listAdminEvents(token, signal))
const summary = useAdminRequest((token, signal) => getBookingSummary(token, signal))

const loading = computed(() => !events.data.value || !summary.data.value)
const error = computed(() => events.error.value ?? summary.error.value)

const totals = computed(() => {
  const list = events.data.value ?? []
  const seats = list.reduce(
    (sum, event) => ({
      total: sum.total + event.seat_counts.total,
      sold: sum.sold + event.seat_counts.sold,
      held: sum.held + event.seat_counts.held,
    }),
    { total: 0, sold: 0, held: 0 },
  )
  return {
    events: list.length,
    onSale: list.filter((event) => event.status === 'ON_SALE').length,
    draft: list.filter((event) => event.status === 'DRAFT').length,
    ...seats,
    occupancy: seats.total ? ((seats.sold / seats.total) * 100).toFixed(1) : '0.0',
  }
})

/** @param {number} part @param {number} whole */
function percent(part, whole) {
  return whole ? `${((part / whole) * 100).toFixed(1)}%` : '0%'
}

function refresh() {
  void events.refresh()
  void summary.refresh()
}
</script>

<template>
  <div class="admin-page">
    <header class="admin-page__head">
      <div>
        <h1 tabindex="-1">Overview</h1>
        <p class="admin-page__lede">Inventory occupancy and booking outcomes across all events.</p>
      </div>
      <button type="button" class="btn btn--sm" :disabled="events.loading.value" @click="refresh">
        <RefreshCw :size="14" aria-hidden="true" /> Refresh
      </button>
    </header>

    <BaseErrorState v-if="error && loading" :message="error" @retry="refresh" />

    <div v-else-if="loading" class="kpi-grid" aria-busy="true">
      <span class="sr-only" role="status">Loading overview</span>
      <div v-for="item in 4" :key="item" class="plate plate-pad" aria-hidden="true">
        <div class="pulse kpi-skeleton" />
      </div>
    </div>

    <template v-else-if="events.data.value && summary.data.value">
      <div class="kpi-grid">
        <section class="plate plate-pad kpi" aria-labelledby="kpi-events">
          <h2 id="kpi-events" class="etch kpi__label">Total events</h2>
          <p class="etch kpi__value kpi__value--lime" data-kpi="events">{{ totals.events }}</p>
          <p class="muted kpi__note">{{ totals.onSale }} on sale · {{ totals.draft }} draft</p>
        </section>
        <section class="plate plate-pad kpi" aria-labelledby="kpi-occupancy">
          <h2 id="kpi-occupancy" class="etch kpi__label">Seat occupancy</h2>
          <p class="etch kpi__value" data-kpi="occupancy">{{ totals.occupancy }}%</p>
          <p class="muted kpi__note">
            {{ totals.sold }} sold · {{ totals.held }} held of {{ totals.total }} seats
          </p>
        </section>
        <section class="plate plate-pad kpi" aria-labelledby="kpi-bookings">
          <h2 id="kpi-bookings" class="etch kpi__label">Bookings by status</h2>
          <ul class="kpi__tags">
            <li class="tag tag--lime">Confirmed {{ summary.data.value.counts.CONFIRMED }}</li>
            <li class="tag">Pending {{ summary.data.value.counts.PENDING }}</li>
            <li class="tag tag--signal">Failed {{ summary.data.value.counts.FAILED }}</li>
            <li class="tag tag--signal">Expired {{ summary.data.value.counts.EXPIRED }}</li>
          </ul>
          <p class="muted kpi__note" data-kpi="bookings">
            {{ summary.data.value.total }} bookings in total
          </p>
        </section>
        <section class="plate plate-pad kpi" aria-labelledby="kpi-sales">
          <h2 id="kpi-sales" class="etch kpi__label">Confirmed mock sales</h2>
          <template v-if="summary.data.value.confirmed_sales.length">
            <p
              v-for="sale in summary.data.value.confirmed_sales"
              :key="sale.currency"
              class="etch kpi__value kpi__value--lime kpi__value--money"
            >
              {{ money(sale.amount_minor, sale.currency) }}
            </p>
          </template>
          <p v-else class="etch kpi__value kpi__value--money">None yet</p>
          <p class="muted kpi__note">
            {{ summary.data.value.counts.CONFIRMED }} confirmed orders, mock cards only
          </p>
        </section>
      </div>

      <section class="plate plate-pad occupancy" aria-labelledby="occupancy-heading">
        <div class="occupancy__head">
          <h2 id="occupancy-heading">Per-event occupancy</h2>
          <ul class="occupancy__legend" aria-label="Bar key">
            <li><span class="occupancy__swatch occupancy__swatch--sold"></span>Sold</li>
            <li><span class="occupancy__swatch occupancy__swatch--held"></span>Held</li>
          </ul>
        </div>
        <p v-if="events.data.value.length === 0" class="muted">No events yet.</p>
        <ul v-else class="occupancy__list">
          <li v-for="event in events.data.value" :key="event.id" class="occupancy__row">
            <div class="occupancy__line">
              <span class="occupancy__title"
                >{{ event.title }}
                <span class="tag" :class="{ 'tag--lime': event.status === 'ON_SALE' }">{{
                  event.status
                }}</span></span
              >
              <span class="etch muted occupancy__counts"
                >{{ event.seat_counts.sold }} sold · {{ event.seat_counts.held }} held ·
                {{ event.seat_counts.available }} available</span
              >
            </div>
            <div
              class="meter occupancy__bar"
              role="img"
              :aria-label="`${event.title}: ${percent(event.seat_counts.sold, event.seat_counts.total)} sold, ${percent(event.seat_counts.held, event.seat_counts.total)} held`"
            >
              <div
                class="meter__fill"
                :style="{ width: percent(event.seat_counts.sold, event.seat_counts.total) }"
              />
              <div
                class="meter__fill meter__fill--signal"
                :style="{ width: percent(event.seat_counts.held, event.seat_counts.total) }"
              />
            </div>
          </li>
        </ul>
      </section>
    </template>
  </div>
</template>

<style scoped>
.kpi-grid {
  display: grid;
  gap: 0.875rem;
  margin-bottom: 1.25rem;
}
@media (min-width: 37.5rem) {
  .kpi-grid {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (min-width: 68.75rem) {
  .kpi-grid {
    grid-template-columns: repeat(4, minmax(0, 1fr));
  }
}
.kpi-skeleton {
  height: 5.5rem;
}
.kpi {
  display: grid;
  align-content: start;
  gap: 0.375rem;
}
.kpi__label {
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.kpi__value {
  color: var(--cream);
  font-size: 1.75rem;
  line-height: 1.2;
}
.kpi__value--lime {
  color: var(--lime);
}
.kpi__value--money {
  font-size: 1.375rem;
}
.kpi__note {
  font-size: 0.75rem;
}
.kpi__tags {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  margin: 0.25rem 0;
  padding: 0;
  list-style: none;
}
.occupancy {
  display: grid;
  gap: 1rem;
}
.occupancy__head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 0.75rem;
}
.occupancy__head h2 {
  color: var(--cream);
  font-size: 1.125rem;
}
.occupancy__legend {
  display: flex;
  gap: 0.875rem;
  margin: 0;
  padding: 0;
  list-style: none;
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.occupancy__legend li {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
}
.occupancy__swatch {
  width: 0.625rem;
  height: 0.625rem;
}
.occupancy__swatch--sold {
  background: var(--lime);
}
.occupancy__swatch--held {
  background: var(--signal);
}
.occupancy__list {
  display: grid;
  gap: 0.875rem;
  margin: 0;
  padding: 0;
  list-style: none;
}
.occupancy__line {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 0.5rem;
  margin-bottom: 0.375rem;
}
.occupancy__title {
  display: inline-flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  font-size: 0.875rem;
  font-weight: 600;
}
.occupancy__counts {
  font-size: 0.75rem;
}
.occupancy__bar {
  height: 0.5625rem;
}
</style>
