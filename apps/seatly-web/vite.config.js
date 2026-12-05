// Vite build and dev-server settings. The browser only ever calls same-origin /api paths;
// in development this proxy forwards them to the two public service APIs.
import { fileURLToPath, URL } from 'node:url'
import { defineConfig, loadEnv } from 'vite'
import vue from '@vitejs/plugin-vue'

const DEFAULT_EVENT_API = 'http://127.0.0.1:8080'
const DEFAULT_BOOKING_API = 'http://127.0.0.1:8082'

export default defineConfig(({ mode }) => {
  // Load every variable (empty prefix) so the proxy targets never need a VITE_ prefix,
  // which would expose them to client code.
  const env = loadEnv(mode, process.cwd(), '')

  return {
    plugins: [vue()],
    resolve: {
      alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
    },
    server: {
      port: 5173,
      strictPort: true,
      proxy: {
        '/api/events': env.SEATLY_EVENT_API_TARGET || DEFAULT_EVENT_API,
        '/api/bookings': env.SEATLY_BOOKING_API_TARGET || DEFAULT_BOOKING_API,
      },
    },
    preview: {
      port: 4173,
      strictPort: true,
      proxy: {
        '/api/events': env.SEATLY_EVENT_API_TARGET || DEFAULT_EVENT_API,
        '/api/bookings': env.SEATLY_BOOKING_API_TARGET || DEFAULT_BOOKING_API,
      },
    },
  }
})
