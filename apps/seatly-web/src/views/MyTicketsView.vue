<!-- My Tickets (FR-WEB-09): the bookings held in this browser tab, with their live status and a
     one-click way back to checkout or the pass. -->
<script setup>
import { RefreshCw } from '@lucide/vue'
import BookingStatusBadge from '@/components/booking/BookingStatusBadge.vue'
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
import { useMyTickets } from '@/composables/useMyTickets.js'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'

const { entries, loading, count, refresh } = useMyTickets()
</script>

<template>
  <div class="tickets-page">
    <section class="band">
      <div class="container band__inner tickets-page__head">
        <div>
          <h1 tabindex="-1">My Tickets</h1>
          <p class="tickets-page__lede">Bookings and seat holds made in this browser tab.</p>
        </div>
        <button
          v-if="count > 0"
          type="button"
          class="btn btn--secondary btn--sm"
          :disabled="loading"
          @click="refresh()"
        >
          <RefreshCw :size="14" aria-hidden="true" /> Refresh
        </button>
      </div>
    </section>

    <section class="band band--alt band--fill">
      <div class="container band__inner">
        <BaseEmptyState
          v-if="count === 0"
          title="No bookings in this tab"
          message="Bookings are kept per browser tab for security: each one's access key never leaves the tab where it was made. Choose an event and hold a seat to see it here."
        >
          <RouterLink to="/" class="btn">Browse events →</RouterLink>
        </BaseEmptyState>

        <div
          v-else-if="loading && entries.length === 0"
          class="tickets-page__list"
          aria-busy="true"
        >
          <span class="sr-only" role="status">Loading your bookings</span>
          <div
            v-for="item in Math.min(count, 3)"
            :key="item"
            class="plate plate-pad"
            aria-hidden="true"
          >
            <div class="pulse tickets-page__skeleton" />
          </div>
        </div>

        <ul v-else class="tickets-page__list" aria-label="Bookings in this tab">
          <li v-for="entry in entries" :key="entry.id" class="plate plate-pad ticket-row">
            <template v-if="entry.booking">
              <div class="ticket-row__main">
                <div class="ticket-row__title">
                  <h2>{{ entry.booking.event_title }}</h2>
                  <BookingStatusBadge :status="entry.booking.status" />
                </div>
                <p class="muted ticket-row__when">
                  <time :datetime="entry.booking.event_starts_at">{{
                    datetime(entry.booking.event_starts_at)
                  }}</time>
                </p>
                <p class="ticket-row__meta">
                  <span class="etch ticket-row__seat">{{ entry.seat }}</span>
                  <span class="mono muted">{{ entry.id }}</span>
                </p>
              </div>
              <div class="ticket-row__side">
                <span class="etch">{{
                  money(entry.booking.amount_minor, entry.booking.currency)
                }}</span>
                <RouterLink
                  v-if="entry.booking.status === 'PENDING'"
                  :to="{ name: 'checkout', params: { bookingId: entry.id } }"
                  class="btn btn--sm"
                  >Complete checkout →</RouterLink
                >
                <RouterLink
                  v-else-if="entry.booking.status === 'CONFIRMED'"
                  :to="{ name: 'booking', params: { bookingId: entry.id } }"
                  class="btn btn--sm"
                  >View pass →</RouterLink
                >
                <RouterLink
                  v-else
                  :to="`/events/${entry.booking.event_id}`"
                  class="btn btn--signal btn--sm"
                  >Choose seats →</RouterLink
                >
              </div>
            </template>
            <div v-else class="ticket-row__main">
              <p class="etch ticket-row__problem">
                {{
                  entry.state === 'gone' ? 'Booking no longer available' : 'Could not load booking'
                }}
              </p>
              <p class="mono muted">{{ entry.id }}</p>
            </div>
          </li>
        </ul>
      </div>
    </section>
  </div>
</template>

<style scoped>
.tickets-page {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.tickets-page__head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 1rem;
}
.tickets-page__lede {
  margin-top: 0.25rem;
  color: var(--ink-muted);
  font-size: 0.875rem;
}
.tickets-page__head .btn {
  --focus: var(--ink);
}
.tickets-page__list {
  display: grid;
  gap: 0.875rem;
  margin: 0;
  padding: 0;
  list-style: none;
}
.tickets-page__skeleton {
  height: 4.5rem;
}
.ticket-row {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 1rem;
}
.ticket-row__main {
  display: grid;
  gap: 0.375rem;
  min-width: min(100%, 15rem);
}
.ticket-row__title {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
}
.ticket-row__title h2 {
  color: var(--cream);
  font-size: 1.125rem;
}
.ticket-row__when {
  font-size: 0.8125rem;
}
.ticket-row__meta {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  font-size: 0.75rem;
}
.ticket-row__seat {
  color: var(--lime);
}
.ticket-row__side {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin-left: auto;
}
.ticket-row__problem {
  color: var(--signal);
  font-size: 0.875rem;
}
</style>
