<!-- The concert pass: booking details above a perforation, the QR and ticket reference below.
     Until the ticket is issued the lower half shows the slot content (issuing, pending, stopped).
     Owns the QR Blob URL's lifetime; the SVG is only ever rendered as an <img>. -->
<script setup>
import { ref, watch } from 'vue'
import BookingStatusBadge from '@/components/booking/BookingStatusBadge.vue'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'
import { svgObjectUrl } from '@/utils/download.js'
import TicketQr from './TicketQr.vue'
import TicketActions from './TicketActions.vue'
/** @import { Booking } from '@/types/booking.js' */
/** @import { Ticket } from '@/types/ticket.js' */
const props = defineProps({
  booking: { type: /** @type {import('vue').PropType<Booking>} */ (Object), required: true },
  ticket: { type: /** @type {import('vue').PropType<Ticket | null>} */ (Object), default: null },
  seat: { type: String, required: true },
})
const url = ref('')
watch(
  () => props.ticket?.qr_svg,
  (svg, _previous, onCleanup) => {
    if (!svg) {
      url.value = ''
      return
    }
    const current = svgObjectUrl(svg)
    url.value = current
    onCleanup(() => URL.revokeObjectURL(current))
  },
  { immediate: true },
)
</script>

<template>
  <div class="ticket-delivery">
    <article class="ticket-card plate" aria-labelledby="pass-title">
      <div class="ticket-card__top">
        <div class="ticket-card__masthead">
          <div>
            <span class="micro-label ticket-card__kicker">Seatly pass</span>
            <h1 id="pass-title" tabindex="-1">{{ booking.event_title }}</h1>
          </div>
          <BookingStatusBadge :status="booking.status" />
        </div>
        <dl class="kv">
          <div>
            <dt>Starts</dt>
            <dd>
              <time :datetime="booking.event_starts_at">{{
                datetime(booking.event_starts_at)
              }}</time>
            </dd>
          </div>
          <div>
            <dt>Seat</dt>
            <dd class="etch ticket-card__seat">{{ seat }}</dd>
          </div>
          <div>
            <dt>Amount</dt>
            <dd class="etch">{{ money(booking.amount_minor, booking.currency) }}</dd>
          </div>
          <div>
            <dt>Booking ID</dt>
            <dd class="mono ticket-card__id">{{ booking.id }}</dd>
          </div>
        </dl>
        <slot name="progress" />
      </div>

      <div class="ticket-card__perforation" aria-hidden="true"><span></span></div>

      <div class="ticket-card__bottom">
        <template v-if="ticket">
          <TicketQr :url="url" :reference="ticket.ticket_ref" />
          <div>
            <span class="ticket-card__label">Ticket reference</span>
            <strong class="ticket-card__ref">{{ ticket.ticket_ref }}</strong>
          </div>
        </template>
        <slot v-else />
      </div>
    </article>
    <TicketActions v-if="ticket && url" :url="url" :reference="ticket.ticket_ref" />
  </div>
</template>

<style scoped>
.ticket-delivery {
  max-width: 32.5rem;
  margin-inline: auto;
}
.ticket-card {
  overflow: hidden;
}
.ticket-card__top {
  display: grid;
  gap: 1rem;
  padding: 1.375rem;
}
.ticket-card__masthead {
  display: flex;
  justify-content: space-between;
  align-items: flex-start;
  gap: 0.75rem;
}
.ticket-card__kicker {
  margin-bottom: 0.25rem;
  color: var(--lime);
}
.ticket-card h1 {
  color: var(--cream);
  font-size: 1.375rem;
  overflow-wrap: anywhere;
}
.ticket-card__seat {
  color: var(--lime);
}
.ticket-card__id {
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.ticket-card__perforation {
  position: relative;
  display: flex;
  align-items: center;
  height: 1.25rem;
  padding-inline: 1.125rem;
}
.ticket-card__perforation span {
  width: 100%;
  border-top: 2px dashed rgb(243 238 221 / 0.28);
}
.ticket-card__perforation::before,
.ticket-card__perforation::after {
  content: '';
  position: absolute;
  top: 50%;
  width: 0.875rem;
  height: 0.875rem;
  border-radius: var(--radius-sm);
  background: var(--ground-alt);
  box-shadow: var(--chamfer);
  transform: translateY(-50%);
}
.ticket-card__perforation::before {
  left: -0.4375rem;
}
.ticket-card__perforation::after {
  right: -0.4375rem;
}
.ticket-card__bottom {
  display: flex;
  flex-direction: column;
  align-items: center;
  gap: 0.875rem;
  padding: 1.125rem 1.375rem 1.5rem;
  text-align: center;
}
.ticket-card__label {
  display: block;
  margin-bottom: 0.125rem;
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.ticket-card__ref {
  display: block;
  color: var(--lime);
  font: 700 0.9375rem/1.4 var(--font-mono);
  letter-spacing: 0.02em;
  overflow-wrap: anywhere;
}
</style>
