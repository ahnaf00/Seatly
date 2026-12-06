<!-- Footer plate: what Seatly is, where to go, and an honest note that the data is synthetic. -->
<script setup>
import SeatlyMark from './SeatlyMark.vue'
import { useRuntimeConfig } from '@/composables/useRuntimeConfig.js'

const { environment } = useRuntimeConfig()
</script>

<template>
  <footer class="site-footer">
    <div class="container">
      <div class="plate plate-pad cut-signal site-footer__plate">
        <div class="site-footer__about">
          <p class="site-footer__brand">
            <SeatlyMark :size="18" /><span class="etch">Seatly</span>
          </p>
          <p class="muted">
            Event ticketing demo. Events, seats and customers are synthetic, and payments use mock
            cards only.
          </p>
        </div>
        <nav class="site-footer__links" aria-label="Footer navigation">
          <span class="etch site-footer__heading">Routes</span>
          <RouterLink to="/">Events</RouterLink>
          <RouterLink to="/my-tickets">My Tickets</RouterLink>
          <RouterLink to="/admin">Admin Control Center</RouterLink>
        </nav>
        <dl class="site-footer__specs">
          <span class="etch site-footer__heading">System</span>
          <div>
            <dt>Environment</dt>
            <dd class="etch">{{ environment ?? 'Unknown' }}</dd>
          </div>
          <div>
            <dt>Payments</dt>
            <dd class="etch">Mock cards</dd>
          </div>
          <div>
            <dt>Bookings kept in</dt>
            <dd class="etch">This tab</dd>
          </div>
        </dl>
      </div>
    </div>
  </footer>
</template>

<style scoped>
.site-footer {
  padding-block: 1.5rem 2rem;
  border-top: 1px solid var(--rule);
  background: var(--ground);
}
.site-footer__plate {
  display: grid;
  gap: 1.25rem;
}
@media (min-width: 48rem) {
  .site-footer__plate {
    grid-template-columns: 1.5fr 1fr 1fr;
  }
}
.site-footer__about {
  display: grid;
  gap: 0.5rem;
  align-content: start;
}
.site-footer__about .muted {
  max-width: 42ch;
  font-size: 0.8125rem;
}
.site-footer__brand {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  font-size: 0.9375rem;
}
.site-footer__heading {
  color: var(--lime);
  font-size: 0.75rem;
}
.site-footer__links,
.site-footer__specs {
  display: grid;
  gap: 0.3125rem;
  align-content: start;
  margin: 0;
}
.site-footer__links a {
  width: fit-content;
  color: var(--cream-muted);
  font-size: 0.875rem;
  font-weight: 500;
}
.site-footer__links a:hover {
  color: var(--lime);
}
.site-footer__specs div {
  display: flex;
  gap: 0.375rem;
  color: var(--cream-muted);
  font-size: 0.8125rem;
}
.site-footer__specs dd {
  margin: 0;
  color: var(--cream);
}
</style>
