<!-- The catalogue (FR-WEB-01): hero with instant search and filters, then the on-sale events. -->
<script setup>
import { computed, ref, watch } from 'vue'
import { Search } from '@lucide/vue'
import EventGrid from '@/components/events/EventGrid.vue'
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import { useEvents } from '@/composables/useEvents.js'
import { useAvailability } from '@/composables/useAvailability.js'

/** @typedef {'all' | 'upcoming' | 'available'} Filter */

const { data, loading, error, refresh } = useEvents()
const availability = useAvailability()

const query = ref('')
/** @type {import('vue').Ref<Filter>} */
const filter = ref('all')
const filters = /** @type {const} */ ([
  { value: 'all', label: 'All' },
  { value: 'upcoming', label: 'Upcoming' },
  { value: 'available', label: 'Available' },
])

// "Available" needs every event's seat count, not only the ones scrolled into view.
watch([filter, data], ([current, events]) => {
  if (current === 'available') for (const event of events ?? []) availability.ensure(event.id)
})

const shown = computed(() => {
  const needle = query.value.trim().toLowerCase()
  const now = Date.now()
  return (data.value ?? []).filter((event) => {
    const haystack = `${event.title} ${event.venue.name} ${event.venue.city}`.toLowerCase()
    if (needle && !haystack.includes(needle)) return false
    if (filter.value === 'upcoming') return Date.parse(event.starts_at) > now
    if (filter.value === 'available') {
      const seats = availability.byEvent[event.id]
      // Keep an event while its count is loading or unknown; hide it only when known sold out.
      return !(seats?.state === 'ready' && seats.available === 0)
    }
    return true
  })
})

function reset() {
  query.value = ''
  filter.value = 'all'
}
</script>

<template>
  <div class="events-page">
    <section class="band">
      <div class="container band__inner events-page__hero">
        <div>
          <span class="micro-label">Direct hall allocation</span>
          <h1 class="display" tabindex="-1">Claim your seat in the room.</h1>
          <p class="lede">
            Pick a performance, inspect the live seat map, and hold an exact seat while you pay.
          </p>
        </div>
        <div class="events-page__controls">
          <div class="events-page__search">
            <Search :size="15" aria-hidden="true" />
            <label for="event-search" class="sr-only">Search events by title or venue</label>
            <input
              id="event-search"
              v-model="query"
              type="search"
              class="input input--on-ground"
              placeholder="Search title or venue…"
              autocomplete="off"
            />
          </div>
          <div class="pill-row" role="group" aria-label="Filter events">
            <button
              v-for="option in filters"
              :key="option.value"
              type="button"
              class="pill"
              :aria-pressed="filter === option.value"
              @click="filter = option.value"
            >
              {{ option.label }}
            </button>
          </div>
        </div>
      </div>
    </section>

    <section class="band band--alt band--fill" aria-labelledby="on-sale-heading">
      <div class="container band__inner">
        <div class="events-page__heading">
          <h2 id="on-sale-heading">On sale</h2>
          <span v-if="data" class="tag" role="status">{{ shown.length }} showing</span>
        </div>

        <div v-if="loading && !data" class="events-page__skeletons" aria-busy="true">
          <span class="sr-only" role="status">Loading events</span>
          <div v-for="item in 3" :key="item" class="plate events-page__skeleton" aria-hidden="true">
            <div class="events-page__skeleton-head">
              <div class="pulse events-page__skeleton-date" />
              <div class="events-page__skeleton-lines">
                <div class="pulse events-page__skeleton-line" />
                <div class="pulse events-page__skeleton-line events-page__skeleton-line--short" />
              </div>
            </div>
            <div class="pulse events-page__skeleton-bar" />
            <div class="pulse events-page__skeleton-action" />
          </div>
        </div>

        <BaseErrorState
          v-else-if="error && !data"
          title="Catalogue unavailable"
          :message="error"
          action="Retry catalogue"
          @retry="refresh()"
        />

        <BaseEmptyState
          v-else-if="data && data.length === 0"
          title="No events on sale"
          message="Check back soon for upcoming performances."
        >
          <button type="button" class="btn" @click="refresh()">Refresh events</button>
        </BaseEmptyState>

        <BaseEmptyState
          v-else-if="data && shown.length === 0"
          title="No matching performances"
          message="Clear your search or reset the filter to see every event on sale."
        >
          <button type="button" class="btn" @click="reset">Reset filters</button>
        </BaseEmptyState>

        <EventGrid
          v-else-if="data"
          :events="shown"
          :availability="availability.byEvent"
          @visible="availability.ensure"
        />
      </div>
    </section>
  </div>
</template>

<style scoped>
.events-page {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.events-page__hero {
  display: grid;
  gap: 1.25rem;
}
.events-page__hero .micro-label {
  margin-bottom: 0.5rem;
}
.events-page__hero .lede {
  margin-top: 0.625rem;
}
.events-page__controls {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
}
.events-page__search {
  position: relative;
  flex: 1 1 16rem;
  max-width: 27.5rem;
}
.events-page__search svg {
  position: absolute;
  top: 50%;
  left: 0.75rem;
  color: var(--lime);
  transform: translateY(-50%);
  pointer-events: none;
}
.events-page__search .input {
  padding-left: 2.375rem;
}
.events-page__heading {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 1rem;
  margin-bottom: 1rem;
}
.events-page__skeletons {
  display: grid;
  gap: 1rem;
}
@media (min-width: 45rem) {
  .events-page__skeletons {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
@media (min-width: 67.5rem) {
  .events-page__skeletons {
    grid-template-columns: repeat(3, minmax(0, 1fr));
  }
}
.events-page__skeleton {
  display: grid;
  gap: 1rem;
  padding: 1.25rem 1.25rem 0;
  overflow: hidden;
}
.events-page__skeleton-head {
  display: flex;
  gap: 0.75rem;
}
.events-page__skeleton-date {
  width: 3.375rem;
  height: 3.5rem;
}
.events-page__skeleton-lines {
  display: grid;
  flex: 1;
  gap: 0.5rem;
  align-content: start;
}
.events-page__skeleton-line {
  height: 1.25rem;
  width: 72%;
}
.events-page__skeleton-line--short {
  height: 0.875rem;
  width: 54%;
}
.events-page__skeleton-bar {
  height: 1.375rem;
}
.events-page__skeleton-action {
  height: 2.75rem;
  margin-inline: -1.25rem;
  border-radius: 0;
}
</style>
