// Routes for the customer screens and the Admin Control Center. Views are lazy-loaded so the
// first page stays small; the admin modules load only after the admin area is opened.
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
      path: '/admin',
      component: () => import('@/views/admin/AdminView.vue'),
      meta: { title: 'Admin' },
      children: [
        {
          path: '',
          name: 'admin-overview',
          component: () => import('@/views/admin/AdminOverview.vue'),
          meta: { title: 'Admin overview' },
        },
        {
          path: 'events',
          name: 'admin-events',
          component: () => import('@/views/admin/AdminEvents.vue'),
          meta: { title: 'Admin events' },
        },
        {
          path: 'bookings',
          name: 'admin-bookings',
          component: () => import('@/views/admin/AdminBookings.vue'),
          meta: { title: 'Admin bookings' },
        },
        {
          path: 'system',
          name: 'admin-system',
          component: () => import('@/views/admin/AdminSystem.vue'),
          meta: { title: 'Admin system' },
        },
      ],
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
