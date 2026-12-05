<!-- The programme pairs a stage-light masthead with the live, date-ordered catalogue. -->
<script setup>
import { CalendarDays } from '@lucide/vue'
import EventGrid from '@/components/events/EventGrid.vue'
import { useEvents } from '@/composables/useEvents.js'

const { data, loading, error, refresh } = useEvents()
</script>
<template>
  <div class="programme">
    <div class="programme__masthead">
      <div class="container programme__hero">
        <div class="programme__intro">
          <h1 tabindex="-1">The event <em>programme.</em></h1>
          <p>Choose a performance, explore the seat map and reserve your place.</p>
        </div>
        <svg
          class="programme__art"
          viewBox="0 0 570 260"
          fill="none"
          aria-hidden="true"
          focusable="false"
        >
          <defs>
            <radialGradient id="stage-glow" cx="64%" cy="96%" r="79%">
              <stop stop-color="#e8a04c" stop-opacity=".36" />
              <stop offset="1" stop-color="#e8a04c" stop-opacity="0" />
            </radialGradient>
            <linearGradient id="stage-beam" x1="0" y1="0" x2="1" y2="1">
              <stop stop-color="#ffe3a0" stop-opacity=".45" />
              <stop offset="1" stop-color="#e7b972" stop-opacity="0" />
            </linearGradient>
            <linearGradient id="stage-rails">
              <stop stop-color="#a77d56" stop-opacity=".04" />
              <stop offset=".5" stop-color="#ebc98b" stop-opacity=".75" />
              <stop offset="1" stop-color="#8c6854" stop-opacity=".2" />
            </linearGradient>
          </defs>
          <rect width="570" height="260" fill="url(#stage-glow)" />
          <g stroke="url(#stage-rails)" stroke-width=".8">
            <path
              v-for="line in 29"
              :key="line"
              :d="`M${20 + line * 5} -20 C${180 + line * 4} 6 ${153 + line * 3} 143 ${405 + line * 4} 239`"
            />
          </g>
          <path d="M389 -15 222 242 408 223Z" fill="url(#stage-beam)" />
          <path d="M511 -12 322 225 494 225Z" fill="url(#stage-beam)" opacity=".72" />
          <g transform="rotate(-10 342 226)" stroke="url(#stage-rails)">
            <ellipse
              v-for="ring in 11"
              :key="ring"
              cx="346"
              cy="225"
              :rx="80 + ring * 18"
              :ry="11 + ring * 4.5"
            />
          </g>
        </svg>
      </div>
    </div>
    <section class="container programme__list" aria-labelledby="upcoming-heading">
      <div class="programme__list-heading">
        <h2 id="upcoming-heading">Upcoming events</h2>
        <p v-if="data?.length">
          <CalendarDays :size="16" aria-hidden="true" />{{ data.length }}
          {{ data.length === 1 ? 'event' : 'events' }}
        </p>
      </div>
      <div v-if="loading && !data" class="programme__placeholders" aria-busy="true">
        <span class="sr-only" role="status">Loading events</span>
        <div
          v-for="item in 3"
          :key="item"
          class="programme__placeholder skeleton"
          aria-hidden="true"
        />
      </div>
      <div v-else-if="error" class="panel stack programme__feedback">
        <p role="alert">{{ error }}</p>
        <button type="button" class="button" @click="refresh()">Try again</button>
      </div>
      <EventGrid v-else-if="data?.length" :events="data" />
      <div v-else class="panel stack programme__feedback">
        <h3>No events on sale</h3>
        <p class="muted">Check back for upcoming performances.</p>
        <button type="button" class="button button--secondary" @click="refresh()">
          Refresh events
        </button>
      </div>
    </section>
  </div>
</template>
<style scoped>
.programme__masthead {
  color: #fff9ed;
  background: #27232c;
  overflow: hidden;
}
.programme__hero {
  position: relative;
  display: flex;
  align-items: center;
  min-height: clamp(13rem, 20vw, 17rem);
}
.programme__intro {
  position: relative;
  z-index: 1;
  padding: clamp(2.1rem, 4vw, 3.7rem) 0;
}
.programme h1 {
  max-width: 16ch;
  font-size: clamp(3rem, 6.2vw, 5.8rem);
  line-height: 1;
  font-weight: 470;
}
.programme h1 em {
  display: inline;
  color: #f4cd87;
  font-weight: 450;
}
.programme h1:focus-visible {
  outline-color: var(--color-accent);
}
.programme__intro p {
  max-width: 40ch;
  margin-top: 1rem;
  color: #ded7d8;
  font-size: clamp(0.98rem, 1.3vw, 1.1rem);
}
.programme__art {
  position: absolute;
  right: calc(-1 * var(--gutter));
  bottom: 0;
  height: 100%;
  width: 51%;
  max-width: none;
}
.programme__list {
  padding-block: clamp(1.8rem, 3.7vw, 3.2rem) clamp(2.5rem, 5vw, 4.5rem);
}
.programme__list-heading {
  display: flex;
  justify-content: space-between;
  align-items: baseline;
  gap: 1rem;
  margin-bottom: clamp(1rem, 2vw, 1.6rem);
}
.programme__list-heading h2 {
  font-size: clamp(1.8rem, 2.8vw, 2.65rem);
}
.programme__list-heading p {
  display: inline-flex;
  align-items: center;
  gap: 0.48rem;
  color: var(--color-muted);
  font-size: 0.9rem;
  white-space: nowrap;
}
.programme__placeholders {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(min(100%, 17rem), 1fr));
  gap: 1.5rem;
}
.programme__placeholder {
  min-height: 18rem;
}
.programme__feedback {
  justify-items: start;
}
@media (max-width: 45rem) {
  .programme__intro {
    max-width: 80%;
  }
  .programme__art {
    right: -16%;
    width: 70%;
    opacity: 0.66;
  }
}
@media (max-width: 30rem) {
  .programme__intro {
    max-width: 91%;
  }
  .programme__art {
    right: -42%;
    width: 100%;
    opacity: 0.42;
  }
}
</style>
