<!-- One performance as a machined plate: date, venue, live seat availability, price and action. -->
<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'
/** @import { SeatlyEvent } from '@/types/event.js' */
/** @import { Availability } from '@/composables/useAvailability.js' */

const props = defineProps({
  event: { type: /** @type {import('vue').PropType<SeatlyEvent>} */ (Object), required: true },
  availability: {
    type: /** @type {import('vue').PropType<Availability | null>} */ (Object),
    default: null,
  },
})
const emit = defineEmits({ visible: () => true })

const LOW_AVAILABILITY = 0.2
const startsAt = computed(() => new Date(props.event.starts_at))
const month = new Intl.DateTimeFormat(undefined, { month: 'short' })
const day = new Intl.DateTimeFormat(undefined, { day: '2-digit' })

const ready = computed(() => (props.availability?.state === 'ready' ? props.availability : null))
const percent = computed(() =>
  ready.value && ready.value.total > 0
    ? Math.round((ready.value.available / ready.value.total) * 100)
    : 0,
)
const low = computed(() => ready.value !== null && percent.value <= LOW_AVAILABILITY * 100)

// Ask for availability only once the card is on screen.
/** @type {import('vue').Ref<HTMLElement | null>} */
const root = ref(null)
/** @type {IntersectionObserver | null} */
let observer = null
onMounted(() => {
  if (!('IntersectionObserver' in window) || !root.value) {
    emit('visible')
    return
  }
  observer = new IntersectionObserver((entries) => {
    if (entries.some((entry) => entry.isIntersecting)) {
      emit('visible')
      observer?.disconnect()
    }
  })
  observer.observe(root.value)
})
onBeforeUnmount(() => observer?.disconnect())
</script>

<template>
  <article ref="root" class="event-card plate">
    <div class="event-card__body">
      <div class="event-card__head">
        <div class="event-card__date" aria-hidden="true">
          <span class="etch event-card__month">{{ month.format(startsAt) }}</span>
          <span class="etch event-card__day">{{ day.format(startsAt) }}</span>
        </div>
        <div class="event-card__title">
          <h3>{{ event.title }}</h3>
          <p class="muted">{{ event.venue.name }} · {{ event.venue.city }}</p>
          <p class="mono muted event-card__when">
            <time :datetime="event.starts_at">{{ datetime(event.starts_at) }}</time>
          </p>
        </div>
      </div>

      <div class="event-card__stock">
        <div class="event-card__stock-line">
          <span v-if="ready" class="etch" :class="low ? 'event-card__low' : 'event-card__ok'"
            >{{ ready.available }} of {{ ready.total }} available</span
          >
          <span v-else-if="availability?.state === 'error'" class="etch muted"
            >Availability unavailable</span
          >
          <span v-else class="etch muted">Checking seats…</span>
          <span class="etch event-card__price">{{ money(event.price_minor, event.currency) }}</span>
        </div>
        <div
          class="meter"
          role="progressbar"
          aria-label="Seats available"
          aria-valuemin="0"
          :aria-valuemax="ready?.total ?? 0"
          :aria-valuenow="ready?.available ?? 0"
          :aria-busy="ready ? 'false' : 'true'"
        >
          <div
            class="meter__fill"
            :class="{ 'meter__fill--signal': low }"
            :style="{ width: `${percent}%` }"
          />
        </div>
      </div>
    </div>
    <RouterLink :to="`/events/${event.id}`" class="event-card__action">
      <span>Select seats</span><span aria-hidden="true">→</span>
    </RouterLink>
  </article>
</template>

<style scoped>
.event-card {
  display: flex;
  flex-direction: column;
  justify-content: space-between;
  min-width: 0;
  overflow: hidden;
}
.event-card__body {
  display: grid;
  gap: 1rem;
  padding: 1.25rem;
}
.event-card__head {
  display: flex;
  align-items: flex-start;
  gap: 0.875rem;
}
.event-card__date {
  display: grid;
  min-width: 3.375rem;
  padding: 0.4375rem 0.5rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  box-shadow: var(--chamfer);
  text-align: center;
}
.event-card__month {
  color: var(--lime);
  font-size: 0.6875rem;
}
.event-card__day {
  font-size: 1.25rem;
  line-height: 1.15;
}
.event-card__title {
  display: grid;
  gap: 0.25rem;
  min-width: 0;
}
.event-card__title h3 {
  font-size: 1.1875rem;
  overflow-wrap: anywhere;
}
.event-card__title p {
  font-size: 0.8125rem;
}
.event-card__when {
  font-size: 0.75rem;
}
.event-card__stock {
  display: grid;
  gap: 0.375rem;
}
.event-card__stock-line {
  display: flex;
  justify-content: space-between;
  align-items: center;
  gap: 0.75rem;
  font-size: 0.75rem;
}
.event-card__ok {
  color: var(--lime);
}
.event-card__low {
  color: var(--signal);
}
.event-card__price {
  color: var(--cream);
}
.event-card__action {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 2.875rem;
  padding: 0.75rem 1.25rem;
  background: var(--plate-well);
  color: var(--lime);
  box-shadow: inset 0 1px 0 0 var(--line);
  font: 700 0.8125rem/1.2 var(--font-mono);
  text-transform: uppercase;
  transition:
    background-color var(--motion),
    color var(--motion);
}
.event-card__action:hover {
  background: var(--lime);
  color: var(--on-lime);
}
.event-card__action:focus-visible {
  outline-offset: -3px;
}
</style>
