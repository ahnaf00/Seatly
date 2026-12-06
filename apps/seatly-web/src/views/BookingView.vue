<!-- The pass (FR-WEB-06): booking status, progress, and the ticket once the worker has issued it.
     While the worker answers 202 the pass shows an issuing state and keeps polling. -->
<script setup>
import { computed } from 'vue'
import { ArrowLeft } from '@lucide/vue'
import TicketCard from '@/components/ticket/TicketCard.vue'
import StatusTimeline from '@/components/booking/StatusTimeline.vue'
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import { useBooking } from '@/composables/useBooking.js'
import { useTicket } from '@/composables/useTicket.js'

const MINUTE_MS = 60_000

const props = defineProps({ bookingId: { type: String, required: true } })
const { hasAccess, booking, seatName, error, refresh } = useBooking(props.bookingId)
const confirmed = computed(() => booking.value?.status === 'CONFIRMED')
const ticket = useTicket(props.bookingId, confirmed)

// Hold length is derived from the booking's own timestamps rather than assumed.
const holdMinutes = computed(() => {
  const created = Date.parse(booking.value?.created_at ?? '')
  const expires = Date.parse(booking.value?.hold_expires_at ?? '')
  return created < expires ? Math.round((expires - created) / MINUTE_MS) : null
})
</script>

<template>
  <div class="booking-page">
    <section class="band band--alt band--fill">
      <div class="container band__inner">
        <RouterLink to="/my-tickets" class="back-link"
          ><ArrowLeft :size="14" aria-hidden="true" /> My Tickets</RouterLink
        >

        <BaseEmptyState
          v-if="!hasAccess"
          :heading-level="1"
          tag="Other tab"
          title="This booking can only be viewed in the browser tab where it was made"
          message="For your security, the booking key stays in that tab. Start a new booking here if you need one."
        >
          <RouterLink to="/" class="btn">Browse events</RouterLink>
        </BaseEmptyState>

        <BaseErrorState v-else-if="error && !booking" :message="error" @retry="refresh()" />

        <div v-else-if="!booking" class="booking-page__loading plate" aria-busy="true">
          <h1 class="sr-only" tabindex="-1">Loading booking</h1>
          <div class="pulse booking-page__skeleton" />
        </div>

        <TicketCard
          v-else
          :booking="booking"
          :ticket="ticket.ticket.value"
          :seat="seatName || 'Finding your seat…'"
        >
          <template #progress>
            <StatusTimeline :status="booking.status" :issued="ticket.ticket.value !== null" />
          </template>

          <div v-if="booking.status === 'PENDING'" class="booking-page__state">
            <p class="etch booking-page__state-title">Seat held · not paid yet</p>
            <p class="muted">Complete payment before the hold runs out to receive your pass.</p>
            <RouterLink :to="{ name: 'checkout', params: { bookingId } }" class="btn">
              Continue to payment
            </RouterLink>
          </div>

          <div v-else-if="booking.status === 'FAILED'" class="booking-page__state" role="alert">
            <p class="etch booking-page__state-title booking-page__state-title--signal">
              No pass issued · payment declined
            </p>
            <p class="muted">Payment was declined. Your seat has been released.</p>
            <RouterLink :to="`/events/${booking.event_id}`" class="btn btn--signal"
              >Choose another seat</RouterLink
            >
          </div>

          <div v-else-if="booking.status === 'EXPIRED'" class="booking-page__state" role="alert">
            <p class="etch booking-page__state-title booking-page__state-title--signal">
              Pass void · hold expired
            </p>
            <p class="muted">
              {{
                holdMinutes
                  ? `Your hold expired after ${holdMinutes} minutes.`
                  : 'Your hold expired before payment.'
              }}
              The seat has been released.
            </p>
            <RouterLink :to="`/events/${booking.event_id}`" class="btn btn--signal"
              >Choose another seat</RouterLink
            >
          </div>

          <BaseErrorState
            v-else-if="ticket.error.value"
            title="Ticket not ready"
            :message="ticket.error.value"
            @retry="refresh()"
          />

          <div v-else class="booking-page__state" role="status">
            <span class="spinner spinner--lg booking-page__spinner" aria-hidden="true"></span>
            <p class="etch booking-page__state-title">Issuing your ticket…</p>
            <p class="muted">Payment confirmed. Your QR code appears here in a few seconds.</p>
          </div>
        </TicketCard>
      </div>
    </section>
  </div>
</template>

<style scoped>
.booking-page {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.booking-page__loading {
  max-width: 32.5rem;
  margin-inline: auto;
  padding: 1.375rem;
}
.booking-page__skeleton {
  min-height: 22rem;
}
.booking-page__state {
  display: grid;
  justify-items: center;
  gap: 0.625rem;
  padding-block: 0.75rem;
}
.booking-page__state .muted {
  max-width: 34ch;
  font-size: 0.8125rem;
}
.booking-page__state-title {
  color: var(--lime);
  font-size: 0.875rem;
}
.booking-page__state-title--signal {
  color: var(--signal);
}
.booking-page__spinner {
  color: var(--lime);
}
</style>
