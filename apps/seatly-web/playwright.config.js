// End-to-end smoke tests against a real running stack (no mocks).
// Default: start the backend (docker compose up -d), and Playwright starts or reuses the Vite dev
// server. Set E2E_BASE_URL to test an already-running deployment instead, for example the
// containerised stack at http://localhost:8088 or a DEV environment after a deploy.
import process from 'node:process'
import { defineConfig, devices } from '@playwright/test'

const DEV_SERVER_PORT = 5173
const externalBaseUrl = process.env.E2E_BASE_URL

export default defineConfig({
  testDir: './e2e',
  timeout: 60_000,
  expect: { timeout: 15_000 },
  forbidOnly: Boolean(process.env.CI),
  retries: 0,
  // The journeys share live seat inventory, so they run one after another.
  workers: 1,
  reporter: [['list'], ['html', { open: 'never' }]],
  use: {
    baseURL: externalBaseUrl ?? `http://localhost:${DEV_SERVER_PORT}`,
    trace: 'retain-on-failure',
    screenshot: 'only-on-failure',
  },
  projects: [{ name: 'chromium', use: { ...devices['Desktop Chrome'] } }],
  webServer: externalBaseUrl
    ? undefined
    : {
        command: 'npm run dev',
        port: DEV_SERVER_PORT,
        reuseExistingServer: !process.env.CI,
      },
})
