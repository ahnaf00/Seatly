<!-- Presents a performance as a ticket stub using only its public catalogue fields. -->
<script setup>
import { computed } from 'vue'
import { CalendarDays, MapPin, Ticket } from '@lucide/vue'
import EventPoster from './EventPoster.vue'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'
/** @import { SeatlyEvent } from '@/types/event.js' */

const props = defineProps({
  event: { type: /** @type {import('vue').PropType<SeatlyEvent>} */ (Object), required: true },
})
const startsAt = computed(() => new Date(props.event.starts_at))
const month = new Intl.DateTimeFormat(undefined, { month: 'short' })
const day = new Intl.DateTimeFormat(undefined, { day: '2-digit' })
</script>
<template>
  <article class="event-card">
    <div class="event-card__poster">
      <EventPoster :event-id="event.id" />
      <div class="event-card__stamp" aria-hidden="true">
        <span>{{ month.format(startsAt) }}</span>
        <strong>{{ day.format(startsAt) }}</strong>
      </div>
    </div>
    <div class="event-card__details">
      <h3>{{ event.title }}</h3>
      <p><MapPin :size="16" aria-hidden="true" />{{ event.venue.name }} · {{ event.venue.city }}</p>
      <p>
        <CalendarDays :size="16" aria-hidden="true" /><time :datetime="event.starts_at">{{
          datetime(event.starts_at)
        }}</time>
      </p>
    </div>
    <div class="event-card__stub">
      <span class="event-card__price">{{ money(event.price_minor, event.currency) }}</span>
      <RouterLink :to="`/events/${event.id}`" class="button event-card__cta">
        <Ticket :size="16" aria-hidden="true" /> Choose seats
      </RouterLink>
    </div>
  </article>
</template>
<style scoped>
.event-card {
  display: flex;
  flex-direction: column;
  min-width: 0;
  overflow: hidden;
  background: var(--color-surface);
  border: 1px solid var(--color-border);
  border-radius: var(--radius);
  transition:
    transform var(--motion),
    box-shadow var(--motion);
}
@media (hover: hover) {
  .event-card:hover {
    transform: translateY(-3px);
    box-shadow: var(--shadow);
  }
}
.event-card__poster {
  position: relative;
  aspect-ratio: 2.05 / 1;
  overflow: hidden;
  border-bottom: 1px solid var(--color-border);
}
.event-card__stamp {
  position: absolute;
  inset: 0.85rem auto auto 0.85rem;
  min-width: 3.1rem;
  display: grid;
  justify-items: center;
  padding: 0.24rem 0.4rem 0.32rem;
  border-radius: 0.22rem;
  background: #fff6df;
  color: #2b2221;
  box-shadow: 0 2px 6px #24171b28;
}
.event-card__stamp span {
  text-transform: uppercase;
  font: 700 0.78rem/1.3 var(--font-body);
  letter-spacing: 0.09em;
}
.event-card__stamp strong {
  font: 550 1.75rem/0.94 var(--font-display);
  letter-spacing: -0.04em;
}
.event-card__details {
  display: grid;
  align-content: start;
  gap: 0.36rem;
  flex: 1;
  padding: 1.1rem clamp(0.95rem, 1.7vw, 1.45rem) 1.2rem;
}
.event-card h3 {
  margin-bottom: 0.24rem;
  overflow-wrap: anywhere;
}
.event-card__details p {
  display: flex;
  align-items: baseline;
  gap: 0.48rem;
  color: var(--color-muted);
  font-size: 0.9rem;
  line-height: 1.5;
}
.event-card__details svg {
  flex: none;
  align-self: start;
  margin-top: 0.16rem;
}
.event-card__stub {
  position: relative;
  display: flex;
  flex-wrap: wrap;
  gap: 0.65rem;
  align-items: center;
  justify-content: space-between;
  padding: 0.95rem clamp(0.95rem, 1.7vw, 1.45rem);
  border-top: 1px dashed var(--color-border);
}
.event-card__stub::before,
.event-card__stub::after {
  content: '';
  position: absolute;
  top: 0;
  width: 0.85rem;
  height: 0.85rem;
  background: var(--color-page);
  border: 1px solid var(--color-border);
  border-radius: 50%;
}
.event-card__stub::before {
  left: 0;
  transform: translate(-55%, -50%);
}
.event-card__stub::after {
  right: 0;
  transform: translate(55%, -50%);
}
.event-card__price {
  font: 600 1.25rem/1.2 var(--font-display);
}
.event-card__cta {
  min-height: 2.6rem;
}
</style>
