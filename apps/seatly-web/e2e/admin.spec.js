// Admin Control Center journeys against the running stack (no mocks). The signed-in journeys
// need the stack's admin token in E2E_ADMIN_TOKEN; without it they fail with a clear message.
import process from 'node:process'
import { expect, test } from '@playwright/test'
import { holdSeat, UNIQUE } from './journeys.js'

const ADMIN_TOKEN = process.env.E2E_ADMIN_TOKEN ?? ''

/**
 * Open the admin area and sign in.
 * @param {import('@playwright/test').Page} page
 * @param {string} token
 */
async function signIn(page, token) {
  await page.goto('/admin')
  await page.getByLabel('Admin token').fill(token)
  await page.getByRole('button', { name: 'Sign in' }).click()
}

test('the admin gate rejects a wrong token and keeps nothing', async ({ page }) => {
  await signIn(page, 'not-the-admin-token')
  await expect(page.getByText('Token rejected')).toBeVisible()
  await expect(page.getByLabel('Admin token')).toHaveValue('')
  expect(await page.evaluate(() => sessionStorage.getItem('seatly.admin'))).toBeNull()
})

test.describe('signed in', () => {
  test.beforeAll(() => {
    if (!ADMIN_TOKEN) {
      throw new Error(
        'E2E_ADMIN_TOKEN is not set. Set it to ADMIN_API_TOKEN from the repository-root .env to run the admin journeys.',
      )
    }
  })

  test('the overview shows live counts from the admin APIs', async ({ page }) => {
    await signIn(page, ADMIN_TOKEN)
    await expect(page.getByRole('heading', { level: 1, name: 'Overview' })).toBeVisible()
    await expect(page.locator('[data-kpi="events"]')).toHaveText(/^\s*[1-9]\d*\s*$/)
    await expect(page.locator('[data-kpi="bookings"]')).toHaveText(
      /^\s*[1-9]\d* bookings in total\s*$/,
    )
    await expect(page.getByRole('heading', { name: 'Per-event occupancy' })).toBeVisible()
  })

  test('creating an event adds it to the inventory table', async ({ page }) => {
    const title = `E2E draft ${UNIQUE}`
    const start = new Date(Date.now() + 30 * 24 * 3_600_000)
    const local = new Date(start.getTime() - start.getTimezoneOffset() * 60_000)
      .toISOString()
      .slice(0, 16)

    await signIn(page, ADMIN_TOKEN)
    await page
      .getByRole('navigation', { name: 'Admin' })
      .getByRole('link', { name: 'Events & inventory' })
      .click()
    await page.getByRole('button', { name: 'Create event' }).click()
    const drawer = page.getByRole('dialog', { name: 'Create event' })
    await drawer.getByLabel('Event title').fill(title)
    await drawer.getByLabel('Starts').fill(local)
    await drawer.getByLabel('Price').fill('12.50')
    await drawer.getByLabel('Choose a venue').selectOption({ index: 1 })
    await drawer.getByRole('button', { name: 'Create event' }).click()

    await expect(drawer).toBeHidden()
    const row = page.getByRole('row').filter({ hasText: title })
    await expect(row).toBeVisible()
    await expect(row).toContainText('DRAFT')
    await expect(row).toContainText('12.50')
  })

  test('a booking made in this run appears in the monitor with a masked email', async ({
    page,
  }) => {
    const { bookingId, email } = await holdSeat(page, 'Admin Example')
    await signIn(page, ADMIN_TOKEN)
    await page
      .getByRole('navigation', { name: 'Admin' })
      .getByRole('link', { name: 'Bookings' })
      .click()

    const row = page.locator(`tr[data-booking-id="${bookingId}"]`)
    await expect(row).toBeVisible()
    await expect(row).toContainText(`${email[0]}***@example.test`)
    await expect(row).not.toContainText(email)
    await expect(row).not.toContainText('Admin Example')

    await row.click()
    const inspector = page.getByRole('dialog', { name: 'Order inspector' })
    await expect(inspector).toContainText('Lifecycle')
    await expect(inspector).toContainText('No correlation ID recorded. Search logs by booking ID.')
    await inspector.getByRole('button', { name: 'Close' }).click()
    await expect(inspector).toBeHidden()
  })
})
