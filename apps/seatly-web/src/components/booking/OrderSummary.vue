<!-- Display the immutable event and price snapshot from the reservation. -->
<script setup>
import { CalendarDays, Armchair } from '@lucide/vue'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'
/** @import { Booking } from '@/types/booking.js' */
defineProps({
  booking: { type: /** @type {import('vue').PropType<Booking>} */ (Object), required: true },
  seat: { type: String, required: true },
})
</script>

<template>
  <section class="order-summary" aria-label="Order summary">
    <h2>{{ booking.event_title }}</h2>
    <p>
      <CalendarDays :size="17" aria-hidden="true" /><time :datetime="booking.event_starts_at">{{
        datetime(booking.event_starts_at)
      }}</time>
    </p>
    <p><Armchair :size="17" aria-hidden="true" />{{ seat }}</p>
    <div class="order-summary__total">
      <span>Total</span><strong>{{ money(booking.amount_minor, booking.currency) }}</strong>
    </div>
  </section>
</template>

<style scoped>
.order-summary {
  border: 1px solid var(--color-border);
  background: var(--color-surface);
  padding: clamp(1rem, 3vw, 1.6rem);
  border-radius: 0.75rem;
  color: var(--color-text);
}
.order-summary h2 {
  margin: 0 0 1rem;
  font-size: clamp(1.5rem, 3vw, 2.25rem);
}
.order-summary p {
  display: flex;
  align-items: baseline;
  gap: 0.55rem;
  color: var(--color-muted);
  margin: 0.5rem 0;
}
.order-summary p svg {
  flex-shrink: 0;
  align-self: center;
}
.order-summary__total {
  display: flex;
  justify-content: space-between;
  align-items: baseline;
  gap: 1rem;
  margin-top: 1.2rem;
  padding-top: 1rem;
  border-top: 1px dashed var(--color-border);
}
.order-summary__total strong {
  font-size: 1.25rem;
}
</style>
