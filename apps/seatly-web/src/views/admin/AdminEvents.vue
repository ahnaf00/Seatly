<!-- Events and inventory (FR-ADM-02, FR-ADM-03): searchable, sortable table of every event in any
     status, a read-only seat-map inspector, and the create-event drawer. -->
<script setup>
import { computed, ref } from 'vue'
import { Plus, Search } from '@lucide/vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import SlideOver from '@/components/admin/SlideOver.vue'
import CreateEventForm from '@/components/admin/CreateEventForm.vue'
import SeatMap from '@/components/seats/SeatMap.vue'
import { getAdminSeats, listAdminEvents } from '@/api/admin.api.js'
import { useAdminRequest } from '@/composables/useAdminRequest.js'
import { useUiStore } from '@/stores/ui.store.js'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'

/** @import { AdminEvent } from '@/types/admin.js' */
/** @typedef {'title' | 'venue' | 'starts_at' | 'status' | 'price_minor' | 'available'} SortKey */

const ui = useUiStore()
const events = useAdminRequest((token, signal) => listAdminEvents(token, signal))

const query = ref('')
/** @type {import('vue').Ref<SortKey>} */
const sortKey = ref('starts_at')
const ascending = ref(true)
const columns = /** @type {const} */ ([
  { key: 'title', label: 'Title' },
  { key: 'venue', label: 'Venue' },
  { key: 'starts_at', label: 'Starts' },
  { key: 'status', label: 'Status' },
  { key: 'price_minor', label: 'Price' },
  { key: 'available', label: 'Available / Held / Sold' },
])

/**
 * @param {AdminEvent} event
 * @param {SortKey} key
 * @returns {string | number} The value to sort by.
 */
function sortValue(event, key) {
  if (key === 'venue') return `${event.venue.name} ${event.venue.city}`.toLowerCase()
  if (key === 'available') return event.seat_counts.available
  if (key === 'starts_at') return Date.parse(event.starts_at)
  if (key === 'price_minor') return event.price_minor
  return String(event[key]).toLowerCase()
}

const rows = computed(() => {
  const needle = query.value.trim().toLowerCase()
  const direction = ascending.value ? 1 : -1
  return (events.data.value ?? [])
    .filter(
      (event) =>
        !needle ||
        `${event.title} ${event.venue.name} ${event.venue.city}`.toLowerCase().includes(needle),
    )
    .slice()
    .sort((a, b) => {
      const left = sortValue(a, sortKey.value)
      const right = sortValue(b, sortKey.value)
      return (left < right ? -1 : left > right ? 1 : a.id - b.id) * direction
    })
})

/** @param {SortKey} key */
function sortBy(key) {
  if (sortKey.value === key) ascending.value = !ascending.value
  else {
    sortKey.value = key
    ascending.value = true
  }
}

/** @param {SortKey} key */
function ariaSort(key) {
  if (sortKey.value !== key) return 'none'
  return ascending.value ? 'ascending' : 'descending'
}

// Seat-map inspector.
/** @type {import('vue').Ref<AdminEvent | null>} */
const inspected = ref(null)
const seats = useAdminRequest(
  (token, signal) => getAdminSeats(inspected.value?.id ?? 0, token, signal),
  { immediate: false },
)
/** @param {AdminEvent} event */
function inspect(event) {
  inspected.value = event
  seats.data.value = null
  void seats.refresh()
}

// Create event.
const creating = ref(false)
/** @param {AdminEvent} created */
function onCreated(created) {
  creating.value = false
  ui.notify(`Created “${created.title}”`, 'success')
  void events.refresh()
}
</script>

<template>
  <div class="admin-page">
    <header class="admin-page__head">
      <div>
        <h1 tabindex="-1">Events &amp; inventory</h1>
        <p class="admin-page__lede">Every event in any status, with live seat counts.</p>
      </div>
      <button type="button" class="btn" @click="creating = true">
        <Plus :size="15" aria-hidden="true" /> Create event
      </button>
    </header>

    <div class="admin-page__controls">
      <div class="search">
        <Search :size="15" aria-hidden="true" />
        <label for="admin-event-search" class="sr-only">Search events by title or venue</label>
        <input
          id="admin-event-search"
          v-model="query"
          type="search"
          class="input input--on-ground"
          placeholder="Search title or venue…"
          autocomplete="off"
        />
      </div>
      <span v-if="events.data.value" class="tag" role="status">{{ rows.length }} events</span>
    </div>

    <BaseErrorState
      v-if="events.error.value && !events.data.value"
      :message="events.error.value"
      @retry="events.refresh()"
    />

    <div v-else class="plate table-wrap">
      <table class="table">
        <caption class="sr-only">
          Events, sortable by column
        </caption>
        <thead>
          <tr>
            <th
              v-for="column in columns"
              :key="column.key"
              scope="col"
              :aria-sort="ariaSort(column.key)"
            >
              <button type="button" class="sort" @click="sortBy(column.key)">
                {{ column.label }}
                <span aria-hidden="true">{{
                  sortKey === column.key ? (ascending ? '↑' : '↓') : ''
                }}</span>
              </button>
            </th>
            <th scope="col" class="table__actions">Action</th>
          </tr>
        </thead>
        <tbody>
          <tr v-if="!events.data.value">
            <td colspan="7" class="table__empty" aria-busy="true">Loading events…</td>
          </tr>
          <tr v-else-if="rows.length === 0">
            <td colspan="7" class="table__empty">No matching events.</td>
          </tr>
          <template v-else>
            <tr v-for="event in rows" :key="event.id" :data-event-id="event.id">
              <td class="admin-events__title">{{ event.title }}</td>
              <td class="admin-events__nowrap">
                {{ event.venue.name }} <span class="muted">· {{ event.venue.city }}</span>
              </td>
              <td class="admin-events__nowrap">
                <time :datetime="event.starts_at">{{ datetime(event.starts_at) }}</time>
              </td>
              <td>
                <span class="tag" :class="{ 'tag--lime': event.status === 'ON_SALE' }">{{
                  event.status
                }}</span>
              </td>
              <td class="etch">{{ money(event.price_minor, event.currency) }}</td>
              <td class="etch admin-events__nowrap">
                {{ event.seat_counts.available }} / {{ event.seat_counts.held }} /
                {{ event.seat_counts.sold }}
              </td>
              <td class="table__actions">
                <button type="button" class="btn btn--secondary btn--sm" @click="inspect(event)">
                  Inspect seat map<span class="sr-only"> for {{ event.title }}</span>
                </button>
              </td>
            </tr>
          </template>
        </tbody>
      </table>
    </div>

    <SlideOver
      :open="inspected !== null"
      :title="inspected ? `${inspected.title} · Seat map` : 'Seat map'"
      :subtitle="
        inspected
          ? `${inspected.venue.name} · ${inspected.seat_counts.available} available, ${inspected.seat_counts.held} held, ${inspected.seat_counts.sold} sold`
          : ''
      "
      @close="inspected = null"
    >
      <BaseErrorState
        v-if="seats.error.value"
        :message="seats.error.value"
        @retry="seats.refresh()"
      />
      <SeatMap
        v-else-if="seats.data.value && inspected"
        :seats="seats.data.value"
        :selected-id="null"
        :price="money(inspected.price_minor, inspected.currency)"
        readonly
      />
      <p v-else class="muted" role="status">Loading seats…</p>
    </SlideOver>

    <SlideOver
      :open="creating"
      title="Create event"
      subtitle="Schedule, price and venue. A new venue can have up to 10 sections and 500 seats."
      @close="creating = false"
    >
      <CreateEventForm v-if="creating" @created="onCreated" @cancel="creating = false" />
    </SlideOver>
  </div>
</template>

<style scoped>
.sort {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  padding: 0;
  border: 0;
  background: none;
  font: inherit;
  color: inherit;
}
.sort:hover {
  color: var(--lime);
}
.table__actions {
  text-align: right;
}
.admin-events__title {
  min-width: 10rem;
  font-weight: 600;
}
.admin-events__nowrap {
  white-space: nowrap;
}
</style>
