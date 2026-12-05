<!-- Seat selection: event header, live seat map, selection summary and the hold form. -->
<script setup>
import { computed, watch } from 'vue'
import { useRouter } from 'vue-router'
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
import { useUiStore } from '@/stores/ui.store.js'
import { money } from '@/utils/money.js'

const props = defineProps({ eventId: { type: Number, required: true } })
const router = useRouter()
const ui = useUiStore()

const event = useEvent(props.eventId)
const seatMap = useSeatMap(props.eventId)
const hold = useCreateBooking()

const notFound = computed(
  () => event.failure.value instanceof ApiError && event.failure.value.status === 404,
)
const price = computed(() =>
  event.data.value ? money(event.data.value.price_minor, event.data.value.currency) : '',
)

watch(seatMap.lostSelection, () =>
  ui.notify('That seat is no longer available. Please pick another.'),
)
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
    seatMap.clearSelection()
    await seatMap.refresh()
  }
}
</script>

<template>
  <div class="container seats-page">
    <BaseEmptyState
      v-if="notFound"
      :heading-level="1"
      title="Event not found"
      message="This event may have ended or been removed."
    >
      <RouterLink to="/" class="button">See all events</RouterLink>
    </BaseEmptyState>

    <BaseErrorState
      v-else-if="event.error.value"
      :message="event.error.value"
      @retry="event.refresh()"
    />

    <template v-else>
      <EventHeader v-if="event.data.value" :event="event.data.value" />
      <div v-else class="seats-page__header-skeleton" aria-busy="true">
        <h1 class="sr-only" tabindex="-1">Loading event</h1>
        <div class="skeleton seats-page__line seats-page__line--title" />
        <div class="skeleton seats-page__line" />
      </div>

      <div class="seats-page__layout">
        <section class="seats-page__map" aria-labelledby="map-heading">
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
          <div v-else class="skeleton seats-page__map-skeleton" aria-busy="true">
            <span class="sr-only" role="status">Loading seats</span>
          </div>
        </section>

        <aside class="seats-page__aside panel">
          <SelectionSummary :seat="seatMap.selectedSeat.value" :price="price" />
          <HoldForm
            :disabled="!seatMap.selectedSeat.value"
            :submitting="hold.submitting.value"
            :error="hold.error.value"
            @submit="holdSeat"
          />
        </aside>
      </div>
    </template>
  </div>
</template>

<style scoped>
.seats-page {
  display: grid;
  gap: clamp(1.4rem, 3vw, 2.4rem);
  padding-block: clamp(1.6rem, 3.5vw, 3rem) clamp(2.5rem, 5vw, 4.5rem);
}
.seats-page__header-skeleton {
  display: grid;
  gap: 0.8rem;
}
.seats-page__line {
  height: 1.1rem;
  width: min(24rem, 70%);
}
.seats-page__line--title {
  height: 3rem;
  width: min(34rem, 90%);
}
.seats-page__layout {
  display: grid;
  gap: clamp(1rem, 2.5vw, 2rem);
  align-items: start;
}
.seats-page__map {
  min-width: 0;
}
.seats-page__map-skeleton {
  min-height: 24rem;
  border-radius: 1rem;
}
.seats-page__aside {
  display: grid;
  gap: var(--space-4);
}
@media (min-width: 62rem) {
  .seats-page__layout {
    grid-template-columns: minmax(0, 1fr) minmax(19rem, 23rem);
  }
  .seats-page__aside {
    position: sticky;
    top: 5.5rem;
  }
}
</style>
