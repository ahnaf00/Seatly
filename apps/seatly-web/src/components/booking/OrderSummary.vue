<!-- Display the immutable event and price snapshot from the reservation. -->
<script setup>
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'
/** @import { Booking } from '@/types/booking.js' */
defineProps({
  booking: { type: /** @type {import('vue').PropType<Booking>} */ (Object), required: true },
  seat: { type: String, required: true },
})
</script>

<template>
  <dl class="order-summary">
    <div>
      <dt>Event</dt>
      <dd class="order-summary__title">{{ booking.event_title }}</dd>
    </div>
    <div>
      <dt>Date and time</dt>
      <dd>
        <time :datetime="booking.event_starts_at">{{ datetime(booking.event_starts_at) }}</time>
      </dd>
    </div>
    <div>
      <dt>Seat</dt>
      <dd class="etch order-summary__seat">{{ seat }}</dd>
    </div>
    <div class="order-summary__total">
      <dt>Total</dt>
      <dd class="etch">{{ money(booking.amount_minor, booking.currency) }}</dd>
    </div>
  </dl>
</template>

<style scoped>
.order-summary {
  display: grid;
  gap: 0.75rem;
  margin: 0;
}
.order-summary dt {
  margin-bottom: 0.125rem;
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.order-summary dd {
  margin: 0;
  font-size: 0.875rem;
}
.order-summary__title {
  font-weight: 600;
}
.order-summary__seat {
  color: var(--lime);
}
.order-summary__total {
  display: flex;
  justify-content: space-between;
  align-items: center;
  padding-top: 0.75rem;
  border-top: 1px solid var(--line);
}
.order-summary__total dt {
  margin: 0;
  color: var(--cream);
  font-size: 0.875rem;
  font-weight: 600;
}
.order-summary__total dd {
  font-size: 1.0625rem;
}
</style>
