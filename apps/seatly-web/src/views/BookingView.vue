<!-- Booking status: badge, progress timeline, and the ticket once the worker has issued it. -->
<script setup>
import { computed } from 'vue'
import TicketCard from '@/components/ticket/TicketCard.vue'
import BookingStatusBadge from '@/components/booking/BookingStatusBadge.vue'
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
  <div class="container booking-page">
    <BaseEmptyState
      v-if="!hasAccess"
      :heading-level="1"
      title="This booking can only be viewed in the browser tab where it was made"
      message="For your security, the booking key stays in that tab. Start a new booking here if you need one."
    >
      <RouterLink to="/" class="button">Browse events</RouterLink>
    </BaseEmptyState>

    <BaseErrorState v-else-if="error && !booking" :message="error" @retry="refresh()" />

    <div v-else-if="!booking" aria-busy="true">
      <h1 class="sr-only" tabindex="-1">Loading booking</h1>
      <div class="skeleton booking-page__skeleton" />
    </div>

    <template v-else>
      <header class="booking-page__heading">
        <h1 tabindex="-1">Your booking</h1>
        <BookingStatusBadge :status="booking.status" />
      </header>
      <StatusTimeline :status="booking.status" :issued="ticket.ticket.value !== null" />

      <div v-if="booking.status === 'PENDING'" class="panel booking-page__notice">
        <p>Your seat is held but not paid yet.</p>
        <RouterLink :to="{ name: 'checkout', params: { bookingId } }" class="button">
          Continue to payment
        </RouterLink>
      </div>

      <div v-else-if="booking.status === 'FAILED'" class="panel booking-page__notice" role="alert">
        <p class="booking-page__problem">Payment was declined. Your seat has been released.</p>
        <RouterLink :to="`/events/${booking.event_id}`" class="button"
          >Choose another seat</RouterLink
        >
      </div>

      <div v-else-if="booking.status === 'EXPIRED'" class="panel booking-page__notice" role="alert">
        <p class="booking-page__problem">
          {{
            holdMinutes
              ? `Your hold expired after ${holdMinutes} minutes.`
              : 'Your hold expired before payment.'
          }}
          The seat has been released.
        </p>
        <RouterLink :to="`/events/${booking.event_id}`" class="button"
          >Choose another seat</RouterLink
        >
      </div>

      <template v-else>
        <TicketCard
          v-if="ticket.ticket.value"
          :booking="booking"
          :ticket="ticket.ticket.value"
          :seat="seatName || 'Finding your seat…'"
        />
        <BaseErrorState
          v-else-if="ticket.error.value"
          :message="ticket.error.value"
          @retry="refresh()"
        />
        <div v-else class="booking-page__issuing" role="status">
          <div class="skeleton booking-page__ticket-skeleton" aria-hidden="true" />
          <p>Payment confirmed. Issuing your ticket…</p>
        </div>
      </template>
    </template>
  </div>
</template>

<style scoped>
.booking-page {
  display: grid;
  gap: clamp(1rem, 2.5vw, 1.6rem);
  padding-block: clamp(1.6rem, 3.5vw, 3rem) clamp(2.5rem, 5vw, 4.5rem);
}
.booking-page__heading {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.8rem 1.2rem;
}
.booking-page__notice {
  display: grid;
  gap: var(--space-3);
  justify-items: start;
}
.booking-page__problem {
  color: var(--color-danger);
  font-weight: 650;
}
.booking-page__issuing {
  display: grid;
  gap: var(--space-2);
  color: var(--color-muted);
}
.booking-page__ticket-skeleton {
  min-height: 15rem;
  border-radius: 0.7rem;
}
.booking-page__skeleton {
  min-height: 18rem;
}
</style>
