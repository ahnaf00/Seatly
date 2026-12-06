// Routes for the customer screens. Views are lazy-loaded so the first page stays small.
import { createRouter, createWebHistory } from 'vue-router'
import EventsView from '@/views/EventsView.vue'

const APP_NAME = 'Seatly'

const router = createRouter({
  history: createWebHistory(import.meta.env.BASE_URL),
  routes: [
    { path: '/', name: 'events', component: EventsView, meta: { title: 'Events' } },
    {
      path: '/events/:eventId(\\d+)',
      name: 'event-seats',
      component: () => import('@/views/EventSeatsView.vue'),
      props: (route) => ({ eventId: Number(route.params.eventId) }),
      meta: { title: 'Choose a seat' },
    },
    {
      path: '/bookings/:bookingId/checkout',
      name: 'checkout',
      component: () => import('@/views/CheckoutView.vue'),
      props: true,
      meta: { title: 'Checkout' },
    },
    {
      path: '/bookings/:bookingId',
      name: 'booking',
      component: () => import('@/views/BookingView.vue'),
      props: true,
      meta: { title: 'Your booking' },
    },
    {
      path: '/my-tickets',
      name: 'my-tickets',
      component: () => import('@/views/MyTicketsView.vue'),
      meta: { title: 'My Tickets' },
    },
    {
      path: '/:pathMatch(.*)*',
      name: 'not-found',
      component: () => import('@/views/NotFoundView.vue'),
      meta: { title: 'Page not found' },
    },
  ],
  scrollBehavior(_to, _from, savedPosition) {
    return savedPosition ?? { top: 0 }
  },
})

router.afterEach((to) => {
  const title = typeof to.meta.title === 'string' ? to.meta.title : ''
  document.title = title ? `${title} · ${APP_NAME}` : APP_NAME
})

export default router
