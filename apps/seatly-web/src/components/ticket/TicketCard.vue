<!-- Present one issued admission ticket and manage the QR Blob's lifetime. -->
<script setup>
import { ref, watch } from 'vue'
import { Ticket as TicketIcon } from '@lucide/vue'
import { datetime } from '@/utils/datetime.js'
import { svgObjectUrl } from '@/utils/download.js'
import TicketQr from './TicketQr.vue'
import TicketActions from './TicketActions.vue'
/** @import { Booking } from '@/types/booking.js' */
/** @import { Ticket } from '@/types/ticket.js' */
const props = defineProps({
  booking: { type: /** @type {import('vue').PropType<Booking>} */ (Object), required: true },
  ticket: { type: /** @type {import('vue').PropType<Ticket>} */ (Object), required: true },
  seat: { type: String, required: true },
})
const url = ref('')
watch(
  () => props.ticket.qr_svg,
  (svg, _previous, onCleanup) => {
    const current = svgObjectUrl(svg)
    url.value = current
    onCleanup(() => URL.revokeObjectURL(current))
  },
  { immediate: true },
)
</script>

<template>
  <div class="ticket-delivery">
    <article class="ticket-card" aria-label="Admission ticket">
      <div class="ticket-card__main">
        <div class="ticket-card__masthead">
          <span class="ticket-card__mark"><TicketIcon :size="22" aria-hidden="true" /> Seatly</span>
          <span>Admission ticket</span>
        </div>
        <h2>{{ booking.event_title }}</h2>
        <dl>
          <div>
            <dt>Performance</dt>
            <dd>
              <time :datetime="booking.event_starts_at">{{
                datetime(booking.event_starts_at)
              }}</time>
            </dd>
          </div>
          <div>
            <dt>Seat</dt>
            <dd>{{ seat }}</dd>
          </div>
        </dl>
      </div>
      <div class="ticket-card__stub">
        <TicketQr :url="url" :reference="ticket.ticket_ref" />
        <div>
          <span class="ticket-card__label">Ticket reference</span
          ><strong class="ticket-card__ref">{{ ticket.ticket_ref }}</strong>
        </div>
      </div>
    </article>
    <TicketActions :url="url" :reference="ticket.ticket_ref" />
  </div>
</template>

<style scoped>
.ticket-card {
  --paper: #fff7df;
  --print-ink: #29231d;
  --print-muted: #5d5140;
  --perforation: #988977;
  position: relative;
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(9.5rem, 28%);
  background: var(--paper);
  color: var(--print-ink);
  border-radius: 0.7rem;
  overflow: hidden;
}
.ticket-card__main {
  padding: clamp(1.15rem, 4vw, 2.5rem);
  background: linear-gradient(130deg, #fffaf0 25%, #ffedbf);
}
.ticket-card__masthead {
  display: flex;
  align-items: center;
  justify-content: space-between;
  flex-wrap: wrap;
  gap: 0.6rem;
  padding-bottom: 0.85rem;
  border-bottom: 1px solid var(--perforation);
  font-size: 0.8rem;
  font-weight: 650;
}
.ticket-card__mark {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  font-size: 1.1rem;
}
.ticket-card h2 {
  color: var(--print-ink);
  margin: clamp(1.1rem, 3vw, 2rem) 0;
  font-size: clamp(1.8rem, 5vw, 3.7rem);
  line-height: 1.03;
  letter-spacing: -0.055em;
  overflow-wrap: anywhere;
}
.ticket-card dl {
  display: grid;
  gap: 0.7rem;
  margin: 0;
}
.ticket-card dt,
.ticket-card__label {
  display: block;
  margin-bottom: 0.15rem;
  color: var(--print-muted);
  font-size: 0.78rem;
  font-weight: 650;
}
.ticket-card dd {
  margin: 0;
  font-size: 0.95rem;
}
.ticket-card__stub {
  position: relative;
  display: flex;
  flex-direction: column;
  justify-content: center;
  align-items: center;
  gap: 0.9rem;
  padding: 1rem;
  border-left: 1px dashed var(--perforation);
  text-align: center;
}
.ticket-card__stub::before,
.ticket-card__stub::after {
  content: '';
  position: absolute;
  width: 1.2rem;
  height: 1.2rem;
  left: -0.6rem;
  background: radial-gradient(circle, var(--color-surface) 60%, transparent 65%);
}
.ticket-card__stub::before {
  top: -0.6rem;
}
.ticket-card__stub::after {
  bottom: -0.6rem;
}
.ticket-card__ref {
  display: block;
  margin: 0 auto;
  font-family: ui-monospace, monospace;
  font-size: 0.88rem;
  letter-spacing: 0.035em;
  overflow-wrap: anywhere;
}
@media (max-width: 35rem) {
  .ticket-card {
    grid-template-columns: 1fr;
  }
  .ticket-card__stub {
    flex-direction: row;
    border: 0;
    border-top: 1px dashed var(--perforation);
    text-align: left;
  }
  .ticket-card__stub::before,
  .ticket-card__stub::after {
    top: -0.6rem;
    bottom: auto;
  }
  .ticket-card__stub::after {
    left: auto;
    right: -0.6rem;
  }
}
</style>
