<!-- Bookings monitor (FR-ADM-04): status and event filters, 20 per page, newest first. Emails are
     masked by the API. A row opens the order inspector (FR-ADM-06). -->
<script setup>
import { computed, reactive, ref, watch } from 'vue'
import { Copy } from '@lucide/vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import BookingStatusBadge from '@/components/booking/BookingStatusBadge.vue'
import SlideOver from '@/components/admin/SlideOver.vue'
import OrderInspector from '@/components/admin/OrderInspector.vue'
import { getAdminSeats, listAdminEvents, listBookings } from '@/api/admin.api.js'
import { useAdminRequest } from '@/composables/useAdminRequest.js'
import { useAdminSessionStore } from '@/stores/adminSession.store.js'
import { useUiStore } from '@/stores/ui.store.js'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'
import { seatLabel } from '@/utils/seatLabel.js'

/** @import { AdminBooking } from '@/types/admin.js' */
/** @import { BookingStatus } from '@/types/booking.js' */

const PER_PAGE = 20
const ui = useUiStore()
const session = useAdminSessionStore()

/** @type {{ status: BookingStatus | '', eventId: string, page: number }} */
const filters = reactive({ status: '', eventId: '', page: 1 })
const statuses = /** @type {const} */ ([
  { value: '', label: 'All' },
  { value: 'PENDING', label: 'Pending' },
  { value: 'CONFIRMED', label: 'Confirmed' },
  { value: 'FAILED', label: 'Failed' },
  { value: 'EXPIRED', label: 'Expired' },
])

const events = useAdminRequest((token, signal) => listAdminEvents(token, signal))
const bookings = useAdminRequest((token, signal) =>
  listBookings(
    {
      status: filters.status || undefined,
      eventId: filters.eventId ? Number(filters.eventId) : undefined,
      page: filters.page,
      perPage: PER_PAGE,
    },
    token,
    signal,
  ),
)
watch(
  () => [filters.status, filters.eventId],
  () => {
    filters.page = 1
    void bookings.refresh()
  },
)

const meta = computed(() => bookings.data.value?.meta ?? { page: 1, per_page: PER_PAGE, total: 0 })
const pages = computed(() => Math.max(1, Math.ceil(meta.value.total / meta.value.per_page)))
const range = computed(() => {
  const first = meta.value.total ? (meta.value.page - 1) * meta.value.per_page + 1 : 0
  return { first, last: Math.min(meta.value.page * meta.value.per_page, meta.value.total) }
})

/** @param {number} step */
function turn(step) {
  filters.page = Math.min(pages.value, Math.max(1, filters.page + step))
  void bookings.refresh()
}

// Readable seat labels, one admin seat-map read per event shown.
/** @type {import('vue').Ref<Map<number, Map<number, string>>>} */
const seatNames = ref(new Map())
watch(
  () => bookings.data.value?.data,
  async (rows) => {
    const token = session.token
    if (!rows || !token) return
    const missing = [...new Set(rows.map((row) => row.event_id))].filter(
      (id) => !seatNames.value.has(id),
    )
    for (const eventId of missing) {
      try {
        const seats = await getAdminSeats(eventId, token)
        seatNames.value.set(eventId, new Map(seats.map((seat) => [seat.id, seatLabel(seat)])))
      } catch {
        seatNames.value.set(eventId, new Map())
      }
    }
    seatNames.value = new Map(seatNames.value)
  },
)
/** @param {AdminBooking} booking */
function seatName(booking) {
  return seatNames.value.get(booking.event_id)?.get(booking.seat_id) ?? `Seat ID ${booking.seat_id}`
}

/** @param {string} id */
async function copyId(id) {
  try {
    await navigator.clipboard.writeText(id)
    ui.notify('Booking ID copied', 'success')
  } catch {
    ui.notify('Copy is not available here. Select the ID in the inspector instead.', 'danger')
  }
}

/** @type {import('vue').Ref<AdminBooking | null>} */
const inspected = ref(null)
</script>

<template>
  <div class="admin-page">
    <header class="admin-page__head">
      <div>
        <h1 tabindex="-1">Bookings</h1>
        <p class="admin-page__lede">
          Every booking, newest first. Customer emails are masked; names are never shown.
        </p>
      </div>
    </header>

    <div class="admin-page__controls">
      <div class="pill-row" role="group" aria-label="Filter by status">
        <button
          v-for="option in statuses"
          :key="option.label"
          type="button"
          class="pill"
          :aria-pressed="filters.status === option.value"
          @click="filters.status = option.value"
        >
          {{ option.label }}
        </button>
      </div>
      <div class="admin-bookings__event">
        <label for="booking-event" class="sr-only">Filter by event</label>
        <select id="booking-event" v-model="filters.eventId" class="input input--on-ground">
          <option value="">All events</option>
          <option
            v-for="event in events.data.value ?? []"
            :key="event.id"
            :value="String(event.id)"
          >
            {{ event.title }}
          </option>
        </select>
      </div>
    </div>

    <BaseErrorState
      v-if="bookings.error.value && !bookings.data.value"
      :message="bookings.error.value"
      @retry="bookings.refresh()"
    />

    <template v-else>
      <div class="plate table-wrap" :aria-busy="bookings.loading.value ? 'true' : 'false'">
        <table class="table">
          <caption class="sr-only">
            Bookings. Select a row to open the order inspector.
          </caption>
          <thead>
            <tr>
              <th scope="col">Booking ID</th>
              <th scope="col">Event</th>
              <th scope="col">Seat</th>
              <th scope="col">Amount</th>
              <th scope="col">Status</th>
              <th scope="col">Email</th>
              <th scope="col">Created</th>
            </tr>
          </thead>
          <tbody>
            <tr v-if="!bookings.data.value">
              <td colspan="7" class="table__empty">Loading bookings…</td>
            </tr>
            <tr v-else-if="bookings.data.value.data.length === 0">
              <td colspan="7" class="table__empty">No bookings match these filters.</td>
            </tr>
            <template v-else>
              <tr
                v-for="booking in bookings.data.value.data"
                :key="booking.id"
                class="table__row--link"
                :data-booking-id="booking.id"
                tabindex="0"
                :aria-label="`Inspect booking ${booking.id}`"
                @click="inspected = booking"
                @keydown.enter.prevent="inspected = booking"
                @keydown.space.prevent="inspected = booking"
              >
                <td>
                  <span class="admin-bookings__id">
                    <span class="mono" :title="booking.id">{{ booking.id.slice(0, 8) }}…</span>
                    <button
                      type="button"
                      class="btn btn--secondary btn--ghost-icon"
                      :aria-label="`Copy booking ID ${booking.id}`"
                      @click.stop="copyId(booking.id)"
                      @keydown.stop
                    >
                      <Copy :size="13" aria-hidden="true" />
                    </button>
                  </span>
                </td>
                <td class="admin-bookings__event-title">{{ booking.event_title }}</td>
                <td class="etch admin-bookings__seat">{{ seatName(booking) }}</td>
                <td class="etch">{{ money(booking.amount_minor, booking.currency) }}</td>
                <td><BookingStatusBadge :status="booking.status" /></td>
                <td class="mono admin-bookings__email">{{ booking.customer_email_masked }}</td>
                <td class="admin-bookings__created">
                  <time :datetime="booking.created_at">{{ datetime(booking.created_at) }}</time>
                </td>
              </tr>
            </template>
          </tbody>
        </table>
      </div>

      <nav class="admin-bookings__pager" aria-label="Pages">
        <span class="etch" role="status"
          >Showing {{ range.first }}–{{ range.last }} of {{ meta.total }}</span
        >
        <div class="admin-bookings__pager-buttons">
          <button
            type="button"
            class="btn btn--secondary btn--sm"
            :disabled="filters.page <= 1 || bookings.loading.value"
            @click="turn(-1)"
          >
            Previous
          </button>
          <span class="etch">Page {{ meta.page }} of {{ pages }}</span>
          <button
            type="button"
            class="btn btn--secondary btn--sm"
            :disabled="filters.page >= pages || bookings.loading.value"
            @click="turn(1)"
          >
            Next
          </button>
        </div>
      </nav>
    </template>

    <SlideOver
      :open="inspected !== null"
      title="Order inspector"
      :subtitle="inspected?.id ?? ''"
      @close="inspected = null"
    >
      <OrderInspector v-if="inspected" :booking-id="inspected.id" :seat="seatName(inspected)" />
    </SlideOver>
  </div>
</template>

<style scoped>
.admin-bookings__event {
  min-width: 13rem;
}
.admin-bookings__id {
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
}
.admin-bookings__event-title {
  min-width: 9rem;
}
.admin-bookings__seat,
.admin-bookings__created,
.admin-bookings__email {
  font-size: 0.75rem;
  white-space: nowrap;
}
.admin-bookings__created {
  color: var(--cream-muted);
}
.admin-bookings__pager {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;
  margin-top: 0.875rem;
  font-size: 0.75rem;
}
.admin-bookings__pager-buttons {
  display: flex;
  align-items: center;
  gap: 0.5rem;
}
.admin-bookings__pager .btn {
  --focus: var(--ink);
}
</style>
