// Shared steps for the Playwright journeys.
import { expect } from '@playwright/test'

/** A suffix that keeps this run's synthetic emails and titles apart from earlier runs. */
export const UNIQUE = Date.now().toString(36)

/**
 * Open the first event, hold the last available seat, and arrive at checkout.
 * @param {import('@playwright/test').Page} page
 * @param {string} name Synthetic customer name.
 * @returns {Promise<{ eventPath: string, seatId: string, bookingId: string, email: string }>} Where
 *   the seat was held, and the email used.
 */
export async function holdSeat(page, name) {
  await page.goto('/')
  await expect(page.getByRole('heading', { level: 1 })).toBeVisible()
  await page.getByRole('link', { name: 'Select seats' }).first().click()
  await expect(page).toHaveURL(/\/events\/\d+$/)
  const eventPath = new URL(page.url()).pathname

  const available = page.locator('button[data-seat-id][data-state="Available"]')
  await expect(available.first()).toBeVisible()
  const seat = available.last()
  const seatId = (await seat.getAttribute('data-seat-id')) ?? ''
  await seat.click()
  await expect(page.locator(`button[data-seat-id="${seatId}"]`)).toHaveAttribute(
    'aria-pressed',
    'true',
  )

  const email = `${UNIQUE}.${name.toLowerCase().replace(/\s+/g, '.')}@example.test`
  await page.getByLabel('Name').fill(name)
  await page.getByLabel('Email').fill(email)
  await page.getByRole('button', { name: 'Hold this seat' }).click()
  await expect(page).toHaveURL(/\/bookings\/[0-9a-f-]{36}\/checkout$/)
  await expect(page.getByRole('timer', { name: 'Hold time remaining' })).toBeVisible()
  const bookingId = new URL(page.url()).pathname.split('/')[2] ?? ''
  return { eventPath, seatId, bookingId, email }
}
