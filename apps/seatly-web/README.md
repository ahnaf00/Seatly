# seatly-web

**Purpose:** Let customers browse events, hold a seat, pay with a mock card, and download their pass.

**Owns:** nothing. All data belongs to `event-service` and `booking-service`.

**Talks to:** the public event and booking APIs, and the token-protected admin APIs (`/api/admin/*`), only through same-origin paths.

**Tech:** Vue 3 (`<script setup>`), Vite, Vue Router, Pinia, JavaScript with JSDoc types.

**Requirements covered:** FR-WEB-01 to FR-WEB-09 and the admin UI, FR-ADM-07. FR-WEB-07 and FR-WEB-08 are met by the production image (see [Production image](#production-image)); the `/metrics` exporter sidecar is added with the Kubernetes manifests.

| Requirement | Where |
| --- | --- |
| FR-WEB-01 Event list with search, filters and live availability | `views/EventsView.vue`, `components/events/`, `composables/useAvailability.js` |
| FR-WEB-02 Seat map with availability | `components/seats/`, `composables/useSeatMap.js` |
| FR-WEB-03 Hold form and countdown | `components/booking/HoldForm.vue`, `CountdownRing.vue` |
| FR-WEB-04 Mock card, `tok_decline` declines | `components/booking/MockCardSelector.vue` |
| FR-WEB-05 One idempotency key in `sessionStorage` | `stores/bookingSession.store.js`, `composables/useCheckout.js` |
| FR-WEB-06 Status, ticket polling and download (the pass) | `views/BookingView.vue`, `composables/useTicket.js`, `components/ticket/` |
| FR-WEB-07 Non-root static server, same-origin `/api` | `Dockerfile`, `docker/nginx.conf` |
| FR-WEB-08 Private management port | `docker/nginx.conf` (port 8081) |
| FR-WEB-09 Top navigation, API indicator, runtime environment badge, My Tickets | `components/layout/AppHeader.vue`, `composables/useApiStatus.js`, `composables/useRuntimeConfig.js`, `views/MyTicketsView.vue` |
| FR-ADM-07 Admin Control Center behind a token gate | `views/admin/`, `components/admin/`, `api/admin.api.js`, `stores/adminSession.store.js` |

## Run it locally

Needs Node.js 22.18 or newer. Start the backend first, from the repository root:

```powershell
docker compose up -d
```

Then, in `apps/seatly-web`:

```powershell
npm ci
npm run dev        # http://localhost:5173
```

The Vite dev server proxies `/api/events` (and `/api/admin/events`, `/api/admin/venues`) to `127.0.0.1:8080` and `/api/bookings` (and `/api/admin/bookings`) to `127.0.0.1:8082`, mirroring the ingress. It also answers `/config.json` with `{"environment":"local"}` (set `SEATLY_ENVIRONMENT` in `.env.local` to preview `dev` or `prod`); the build never contains that file. To point it elsewhere, copy `.env.example` to `.env.local` and change the targets. These variables are read only by `vite.config.js` and are never bundled into browser code.

| Script | What it does |
| --- | --- |
| `npm run dev` | Dev server with hot reload and the API proxy |
| `npm run build` | Production bundle in `dist/` |
| `npm run preview` | Serve `dist/` locally, with the same proxy |
| `npm run typecheck` | `vue-tsc` checks the JSDoc types in strict mode |
| `npm run lint` | ESLint, zero warnings allowed |
| `npm run format` | Prettier rewrites formatting |
| `npm run test:unit` | Vitest unit and component tests (mocked API) |
| `npm run test:e2e` | Playwright journeys against the running backend. Run `npx playwright install chromium` once first. |

The checks the pipeline will run: `npm run typecheck && npm run lint && npm run test:unit && npm run build`.

## Production image

```powershell
docker build --platform linux/amd64 -t trainee-30248-seatly-seatly-web:local apps/seatly-web
```

- **Build stage** (`node:22-alpine`): `npm ci`, then `npm run build`. Only `dist/` leaves this stage.
- **Runtime stage** (`nginxinc/nginx-unprivileged:1.30-alpine`): serves `dist/` as UID `10001` on a read-only root filesystem (only `/tmp` is writable). The base image's start-up scripts are skipped because they rewrite files under `/etc/nginx`.
- **Port 8080** serves the app. Routes such as `/bookings/…` fall back to `index.html`. Fingerprinted `/assets/*` are cached for a year; `index.html` is never cached, so a release is picked up on the next visit. Security headers (`docker/security-headers.conf`) include a strict Content Security Policy that allows only same-origin code and `blob:` images for the ticket QR. Each request is logged as one JSON line on stdout, without query strings or customer data.
- **Port 8081** is private: `/health`, `/ready`, and `/stub_status` for the nginx-prometheus-exporter sidecar that publishes `/metrics` in Kubernetes.
- **`/config.json`** (FR-WEB-09) is written to `/tmp` at start-up from `SEATLY_ENVIRONMENT` (`local`, `dev` or `prod`; anything else falls back to `local`) and served with `Cache-Control: no-store`. The header's environment badge reads it, so the same image runs in every environment and changing the variable needs only a restart, not a rebuild.
- **`/api/*` is never served here.** The ingress sends `/api/events` and `/api/bookings` to the two services and everything else to this container, so the browser sees a single origin. Locally, `deploy/local/ingress/nginx.conf` plays the ingress role.

Run it with the rest of the stack from the repository root, then open http://localhost:8088:

```powershell
docker compose up -d --build seatly-web ingress
```

Run the browser journeys against the containers instead of the dev server:

```powershell
$env:E2E_BASE_URL = "http://localhost:8088"; npm run test:e2e; Remove-Item Env:E2E_BASE_URL
```

The admin journeys (`e2e/admin.spec.js`) need the stack's admin token in `E2E_ADMIN_TOKEN`; without it they fail with a message saying so. Load it from the root `.env` without printing it:

```powershell
$env:E2E_ADMIN_TOKEN = (Select-String -Path ..\..\.env -Pattern '^ADMIN_API_TOKEN=(.+)$').Matches[0].Groups[1].Value
npm run test:e2e
Remove-Item Env:E2E_ADMIN_TOKEN
```

The admin journey creates one draft event per run (titled `E2E draft …`) in the local database. Drafts never appear in the public catalogue.

## Admin Control Center

Open http://localhost:5173/admin (dev server) or http://localhost:8088/admin (containers) and sign in with `ADMIN_API_TOKEN` from the root `.env`. The gate checks the token against both admin APIs.

| Route | Module |
| --- | --- |
| `/admin` | Overview: total events, seat occupancy (sold ÷ seats across all events), bookings by status, confirmed mock sales per currency, per-event occupancy bars |
| `/admin/events` | Events and inventory: searchable, sortable table of every event in any status; read-only seat-map inspector; Create event (existing venue, or a new venue with a section builder, at most 10 sections and 500 seats) |
| `/admin/bookings` | Bookings monitor: status and event filters, 20 per page, masked emails, copy booking ID; a row opens the order inspector (lifecycle, payment, outbox, correlation ID) |
| `/admin/system` | Live public API and authenticated admin API checks with measured latency, the runtime environment, and Grafana, Prometheus and Databricks marked "Planned · Week 3" |

- **Token handling:** the token lives only in this tab's `sessionStorage` under `seatly.admin` (separate from customer booking tokens), is sent only as `Authorization: Bearer` to `/api/admin/*`, and never appears in a URL or a log. A 401 clears it and shows "Token rejected"; a 503 "Admin API is disabled" means the services have no token configured. Sign out removes it.
- **No invented data:** every number comes from an admin API response. A booking whose confirmation was never recorded says "No correlation ID recorded. Search logs by booking ID." Planned tools carry no status.
- **Privacy:** the bookings monitor shows the masked email returned by booking-service; customer names are never sent to the browser.

## Folder guide

```
src/
├── main.js            Entry: fonts, global styles, Pinia, router, mount
├── App.vue            Shell: skip link, header, routed page, footer, toasts
├── router/            Customer screens, My Tickets and 404; lazy-loaded views
├── api/               The only code that calls fetch() (admin.api.js for /api/admin/*)
│   ├── http.js        Headers, timeout, problem+json → ApiError, Retry-After
│   ├── errors.js      ApiError and plain-language messages
│   ├── events.api.js  Catalogue, event, seats
│   └── bookings.api.js Create, read, checkout, ticket
├── types/             JSDoc @typedef modules (no runtime code)
├── stores/            Pinia: per-tab booking secrets, the admin token, theme and toast (no API data)
├── composables/       Data and behaviour for views (requests, polling, checkout, countdown)
├── utils/             Pure helpers: money, dates, seat labels, SVG URLs
├── components/
│   ├── base/          Input, empty state, error state
│   ├── layout/        Top plate (nav, environment, API status), footer, mark, theme toggle, toasts
│   ├── events/        Event card with availability bar, grid, header
│   ├── seats/         Seat map, sections, seats, legend, stage, selection summary
│   ├── booking/       Hold form, countdown, card selector, summary, timeline, badge
│   ├── ticket/        Pass card, QR image, download and print actions
│   └── admin/         Token gate, slide-over drawer, create-event form, order inspector
├── views/             One file per route; views/admin/ holds the admin shell and its modules
├── styles/            Design tokens, base, utilities, print
└── __tests__/         Unit and component tests (one folder, *.spec.js)
e2e/                   Playwright journeys (approve, decline, My Tickets, admin)
```

Rule of thumb: views compose components; components only display and emit; composables own state and API calls; `api/` owns HTTP.

## How types work here

The code is plain JavaScript. Types are written as JSDoc comments, for example `/** @param {number} eventId */`. Shared shapes such as `Booking` and `Seat` live in `src/types/` as `@typedef`s and are imported with `/** @import { Booking } from '@/types/booking.js' */`.

`typescript` and `vue-tsc` are development tools only: `npm run typecheck` reads those comments (`checkJs` + `strict` in `jsconfig.json`) and fails on mistakes such as a misspelt field or a missing argument. Nothing is written in TypeScript and nothing is compiled from it. Component props use runtime `defineProps` declarations typed with `PropType`, so they are validated in the browser and checked statically.

## Dependencies

| Package | Why |
| --- | --- |
| `vue` | UI framework |
| `vue-router` | Client-side routes |
| `pinia` | Small store for per-tab session secrets and UI state |
| `@lucide/vue` | Tree-shaken SVG icons (ISC licence), imported per icon |
| `@fontsource/anton`, `@fontsource-variable/ibm-plex-sans`, `@fontsource/ibm-plex-mono` | Self-hosted fonts (OFL), so no external font CDN (the CSP allows only same-origin fonts) |
| `vite`, `@vitejs/plugin-vue` | Dev server, proxy and production build |
| `typescript`, `vue-tsc` | Type-check the JSDoc (dev only) |
| `vitest`, `@vue/test-utils`, `jsdom` | Unit and component tests |
| `@playwright/test` | Browser end-to-end tests |
| `eslint`, `@eslint/js`, `eslint-plugin-vue`, `eslint-plugin-jsdoc`, `eslint-plugin-playwright`, `@vitest/eslint-plugin`, `globals` | Linting, including required JSDoc on exported functions |
| `prettier`, `eslint-config-prettier` | Formatting, with ESLint's style rules switched off |
| `@types/node` | Types for the Node-run config files |

Versions are pinned exactly in `package.json`. TypeScript stays on 6.0 because the ESLint tooling does not support 7 yet.

## Design

**Concept: "Machine plate".** Black machined plates with 1 px chamfered edges sit on a sage ground. Lime is reserved for actions, focus and good news; signal orange for limits (held, sold, declined, expired, errors). Corners are capped at 3 px, and there are no gradients or drop shadows. Display headlines use Anton, UI text IBM Plex Sans, and every machine value (seat codes, prices, IDs, ticket references, timers) IBM Plex Mono.

`styles/tokens.css` holds every design decision as a CSS custom property; `styles/utilities.css` holds the shared building blocks (`.band`, `.plate`, `.btn`, `.tag`, `.pill`, `.input`, `.notice`, `.meter`, `.kv`, `.pulse`, `.spinner`, `.table`).

| Group | Tokens |
| --- | --- |
| Ground (page) | `--ground`, `--ground-alt`, `--ink`, `--ink-muted`, `--rule` |
| Plates | `--plate`, `--plate-well`, `--plate-pulse`, `--cream`, `--cream-muted`, `--line` |
| Signals | `--lime`, `--signal` (and their `-wash` backgrounds), `--on-lime` |
| Edges and focus | `--chamfer`, `--chamfer-strong`, `--chamfer-lime`, `--chamfer-signal`, `--focus` |
| Type | `--font-display` (Anton), `--font-sans` (IBM Plex Sans), `--font-mono` (IBM Plex Mono) |
| Shape, motion, layout | `--radius` (3 px), `--motion` (160 ms), `--shell-width`, `--gutter`, `--header-height` |

Contrast (WCAG 2.1 AA): cream on a plate is 17:1, lime on a plate 14:1, signal orange on a plate 5.8:1 and ink on the ground 11:1. Signal orange is never used as text on the ground. The focus ring is ink on the ground and lime on plates.

The light theme is the sage ground; the dark theme keeps the same plates on a near-black ground. The theme follows the operating system until the visitor uses the toggle, and that choice is saved in `localStorage`.

### Screens

| Route | Screen |
| --- | --- |
| `/` | Events: hero, instant search (title or venue), All / Upcoming / Available filters, cards with a real availability bar (read from each event's seat endpoint when the card scrolls into view) |
| `/events/:eventId` | Seat map with stage, sections, legend and keyboard navigation; reservation plate with the selected seat, display-only price and the hold form |
| `/bookings/:bookingId/checkout` | Approve / Decline mock-card tiles, "Safe retry protection on" (FR-WEB-05, the key is never shown), Pay, retrying, declined and expired states; order summary and hold timer |
| `/bookings/:bookingId` | The pass: status, progress, issuing state while the worker answers 202, QR image, ticket reference, Download SVG and Print pass |
| `/my-tickets` | Every booking held in this tab, re-read with its own token, with links back to checkout or the pass |
| anything else | 404 |

## Accessibility

- Every page has one `h1`. Focus moves to it after each navigation, and a skip link jumps to the content.
- The seat map is a `role="grid"` of real buttons with one tab stop. Arrow keys, Home and End move between seats; Enter or Space selects.
- Seat state is shown by shape and icon as well as colour (outlined square with its number, dashed outline with a clock, cross, filled with a tick), and every seat has a full spoken label.
- The countdown announces only at 2 minutes, 30 seconds and expiry, not every second.
- Form errors and character counters are linked to their inputs with `aria-describedby`. Status changes, the API indicator and toasts use live regions.
- All motion respects `prefers-reduced-motion`. Text colours are chosen for WCAG 2.1 AA contrast in both themes.

## Code walkthrough: one booking from start to finish

1. **Browse.** `EventsView` calls `useEvents()`, which uses `useRequest()` to call `listEvents()` in `api/events.api.js`. `http.js` sends `GET /api/events` with an `X-Correlation-Id`, so the request can be found in the backend logs.
2. **Choose a seat.** `EventSeatsView` loads the event and calls `useSeatMap()`. `usePolling()` refreshes seat availability every 10 seconds and when the window regains focus, and pauses while the tab is hidden. `SeatMap` groups seats by section and row with `seatLayout()`. If a refresh shows the selected seat was taken, the selection clears and a toast explains why.
3. **Hold.** `HoldForm` validates the name and email with the same limits as the backend, then `useCreateBooking()` posts `POST /api/bookings`. The response contains a one-time `access_token`. `bookingSession.store.js` saves it in `sessionStorage` under the booking ID. If the API returns 409, the page says "That seat was just taken" and refreshes the map.
4. **Checkout.** `CheckoutView` reads the booking with that token (`useBooking()`). It resolves `seat_id` into "Section B · Row 5 · Seat 9" from the event's seat list, and shows the hold timer (`CountdownRing`), which counts down to the server's `hold_expires_at`.
5. **Pay, idempotently.** On the first Pay click, `useCheckout()` asks the store for a checkout attempt. The store creates one `crypto.randomUUID()` key, locks the chosen card with it, and saves both. Every later attempt, whether a retry, a second click or a page refresh, gets the same key and card. The backend therefore sees an identical request and replays the stored result instead of charging again. A second click while a request is in flight is ignored in code. 503 errors, network failures and "busy" 409s (with `Retry-After`) are retried with backoff. A 402 means declined; a 409 whose booking state is `EXPIRED` means the hold ran out.
6. **Ticket.** `BookingView` shows the status badge and timeline. Once the booking is `CONFIRMED`, `useTicket()` polls `GET /api/bookings/{id}/ticket`. A 202 carries `Retry-After: 2`, so it waits exactly that long, and it stops when the ticket arrives or the page closes.
7. **Show the QR safely.** The ticket's `qr_svg` is server-supplied markup. `utils/download.js` wraps it in a `Blob` and gives `<img>` an object URL, so any script inside it cannot run. The same URL feeds **Download SVG**, and it is revoked when the ticket unmounts. **Print pass** uses `styles/print.css` to print only the pass, as black ink on white.

## Assumptions and decisions

- Vue Router 5 and Pinia 4 are the current stable releases. Their APIs used here are unchanged from Vue Router 4 and Pinia 2.
- `@lucide/vue` replaces the deprecated `lucide-vue-next` package (same icons).
- Base components were created only where used (`BaseInput`, `BaseEmptyState`, `BaseErrorState`). Buttons use the shared `.btn` class on native `<button>` and `RouterLink` elements, and loading placeholders use the `.pulse` class.
- The booking API returns `seat_id` only, so checkout and the ticket look the seat up in the event's seat list to show a readable label.
- booking-service puts validation messages in `detail`, not a per-field `errors` object, so field-level errors come from client validation and the server message is shown under the form.
- My Tickets lists only bookings whose access token is in this tab's `sessionStorage` (CR-10). A booking made in another tab cannot be listed, by design.
- The header's API indicator listens to the app's own API responses (`onReachability` in `api/http.js`) and sends its own `GET /api/events` only after 30 seconds without API traffic, paused while the tab is hidden. It adds no requests while the customer is active and none in a hidden tab.
