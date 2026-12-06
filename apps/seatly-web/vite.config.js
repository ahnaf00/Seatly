// Vite build and dev-server settings. The browser only ever calls same-origin /api paths;
// in development this proxy forwards them to the two public service APIs.
import { fileURLToPath, URL } from 'node:url'
import { defineConfig, loadEnv } from 'vite'
import vue from '@vitejs/plugin-vue'

const DEFAULT_EVENT_API = 'http://127.0.0.1:8080'
const DEFAULT_BOOKING_API = 'http://127.0.0.1:8082'
const ENVIRONMENTS = ['local', 'dev', 'prod']

/**
 * Same-origin routes, mirroring the ingress (deploy/local/ingress/nginx.conf).
 * @param {Record<string, string>} env Variables loaded by Vite.
 * @returns {Record<string, string>} Path prefix to target.
 */
function apiProxy(env) {
  const events = env.SEATLY_EVENT_API_TARGET || DEFAULT_EVENT_API
  const bookings = env.SEATLY_BOOKING_API_TARGET || DEFAULT_BOOKING_API
  return {
    '/api/events': events,
    '/api/admin/events': events,
    '/api/admin/venues': events,
    '/api/bookings': bookings,
    '/api/admin/bookings': bookings,
  }
}

/**
 * Serves /config.json in `vite dev` and `vite preview` only. In the container nginx serves the
 * file written at start-up from SEATLY_ENVIRONMENT, so the build never ships a copy of it.
 * @param {string | undefined} requested SEATLY_ENVIRONMENT for the dev server.
 * @returns {import('vite').Plugin} The plugin.
 */
function runtimeConfig(requested) {
  const environment = requested && ENVIRONMENTS.includes(requested) ? requested : 'local'
  const body = JSON.stringify({ environment })
  /** @type {import('vite').Connect.NextHandleFunction} */
  const handler = (_req, res) => {
    res.setHeader('Content-Type', 'application/json')
    res.setHeader('Cache-Control', 'no-store')
    res.end(body)
  }
  return {
    name: 'seatly-runtime-config',
    configureServer(server) {
      server.middlewares.use('/config.json', handler)
    },
    configurePreviewServer(server) {
      server.middlewares.use('/config.json', handler)
    },
  }
}

export default defineConfig(({ mode }) => {
  // Load every variable (empty prefix) so the proxy targets never need a VITE_ prefix,
  // which would expose them to client code.
  const env = loadEnv(mode, process.cwd(), '')

  return {
    plugins: [vue(), runtimeConfig(env.SEATLY_ENVIRONMENT)],
    resolve: {
      alias: { '@': fileURLToPath(new URL('./src', import.meta.url)) },
    },
    server: {
      port: 5173,
      strictPort: true,
      proxy: apiProxy(env),
    },
    preview: {
      port: 4173,
      strictPort: true,
      proxy: apiProxy(env),
    },
  }
})
