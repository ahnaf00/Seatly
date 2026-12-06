<!-- Seat selection (FR-WEB-02, FR-WEB-03): event header, live seat map, selection summary and the
     hold form. A 409 shows a toast and a notice, refreshes the map and clears the selection. -->
<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { ArrowLeft, TriangleAlert } from '@lucide/vue'
import EventHeader from '@/components/events/EventHeader.vue'
import SeatMap from '@/components/seats/SeatMap.vue'
import SelectionSummary from '@/components/seats/SelectionSummary.vue'
import HoldForm from '@/components/booking/HoldForm.vue'
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import { ApiError } from '@/api/errors.js'
import { useEvent } from '@/composables/useEvent.js'
import { useSeatMap } from '@/composables/useSeatMap.js'
import { useCreateBooking } from '@/composables/useCreateBooking.js'
import { countAvailable } from '@/composables/useAvailability.js'
import { useUiStore } from '@/stores/ui.store.js'
import { money } from '@/utils/money.js'

const props = defineProps({ eventId: { type: Number, required: true } })
const router = useRouter()
const ui = useUiStore()

const event = useEvent(props.eventId)
const seatMap = useSeatMap(props.eventId)
const hold = useCreateBooking()
const seatJustTaken = ref(false)

const notFound = computed(
  () => event.failure.value instanceof ApiError && event.failure.value.status === 404,
)
const price = computed(() =>
  event.data.value ? money(event.data.value.price_minor, event.data.value.currency) : '',
)
const counts = computed(() =>
  seatMap.loaded.value ? countAvailable(seatMap.seats.value) : { total: null, available: null },
)

watch(seatMap.lostSelection, () =>
  ui.notify('That seat is no longer available. Please pick another.', 'danger'),
)
watch(seatMap.selectedId, (id) => {
  if (id !== null) seatJustTaken.value = false
})
watch(
  () => event.data.value?.title,
  (title) => {
    if (title) document.title = `${title} · Seatly`
  },
)

/** @param {{ name: string, email: string }} customer */
async function holdSeat(customer) {
  const seat = seatMap.selectedSeat.value
  if (!seat) return
  const bookingId = await hold.submit({ eventId: props.eventId, seatId: seat.id, ...customer })
  if (bookingId) {
    await router.push({ name: 'checkout', params: { bookingId } })
  } else if (hold.seatTaken.value) {
    seatJustTaken.value = true
    ui.notify('That seat was just taken. Please pick another.', 'danger')
    seatMap.clearSelection()
    await seatMap.refresh()
  }
}
</script>

<template>
  <div class="seats-page">
    <section class="band">
      <div class="container band__inner">
        <RouterLink to="/" class="back-link"
          ><ArrowLeft :size="14" aria-hidden="true" /> All events</RouterLink
        >
        <EventHeader
          v-if="event.data.value"
          :event="event.data.value"
          :available="counts.available"
          :total="counts.total"
        />
        <div v-else-if="!notFound && !event.error.value" class="seats-page__header-skeleton">
          <h1 class="sr-only" tabindex="-1">Loading event</h1>
          <div class="pulse seats-page__line seats-page__line--title" aria-hidden="true" />
          <div class="pulse seats-page__line" aria-hidden="true" />
        </div>
      </div>
    </section>

    <section class="band band--alt band--fill">
      <div class="container band__inner">
        <BaseEmptyState
          v-if="notFound"
          :heading-level="1"
          tag="Not found"
          tone="signal"
          title="Event not found"
          message="This event may have ended, or it is not on sale."
        >
          <RouterLink to="/" class="btn">See all events</RouterLink>
        </BaseEmptyState>

        <BaseErrorState
          v-else-if="event.error.value"
          :message="event.error.value"
          @retry="event.refresh()"
        />

        <template v-else>
          <div v-if="seatJustTaken" class="notice seats-page__notice" role="alert">
            <TriangleAlert :size="16" aria-hidden="true" />
            <div class="notice__body">
              <strong>That seat was just taken</strong>
              <p>Another guest held it a moment before you. Choose any available seat below.</p>
            </div>
          </div>

          <div class="split">
            <section class="plate plate-pad seats-page__map" aria-labelledby="map-heading">
              <h2 id="map-heading" class="sr-only">Seat map</h2>
              <BaseErrorState
                v-if="seatMap.error.value && !seatMap.loaded.value"
                :message="seatMap.error.value"
                @retry="seatMap.refresh()"
              />
              <SeatMap
                v-else-if="seatMap.loaded.value"
                :seats="seatMap.seats.value"
                :selected-id="seatMap.selectedId.value"
                :price="price"
                @select="seatMap.select"
              />
              <div v-else class="seats-page__map-skeleton" aria-busy="true">
                <span class="sr-only" role="status">Loading seats</span>
                <div class="pulse seats-page__stage" aria-hidden="true" />
                <div v-for="row in 6" :key="row" class="pulse seats-page__row" aria-hidden="true" />
              </div>
            </section>

            <aside class="plate plate-pad split__aside seats-page__aside" aria-label="Reservation">
              <SelectionSummary
                :seat="seatMap.selectedSeat.value"
                :price="price"
                @clear="seatMap.clearSelection()"
              />
              <HoldForm
                :disabled="!seatMap.selectedSeat.value"
                :submitting="hold.submitting.value"
                :error="seatJustTaken ? null : hold.error.value"
                @submit="holdSeat"
              />
            </aside>
          </div>
        </template>
      </div>
    </section>
  </div>
</template>

<style scoped>
.seats-page {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.seats-page__header-skeleton {
  display: grid;
  gap: 0.625rem;
}
.seats-page__line {
  height: 1rem;
  width: min(24rem, 70%);
  background: var(--rule);
}
.seats-page__line--title {
  height: 1.75rem;
  width: min(20rem, 80%);
}
.seats-page__notice {
  margin-bottom: 1.125rem;
}
.seats-page__map {
  min-width: 0;
}
.seats-page__map-skeleton {
  display: grid;
  gap: 0.5rem;
}
.seats-page__stage {
  height: 2.125rem;
  margin-bottom: 0.75rem;
}
.seats-page__row {
  height: 2.125rem;
}
.seats-page__aside {
  display: grid;
  gap: 1.25rem;
}
</style>
