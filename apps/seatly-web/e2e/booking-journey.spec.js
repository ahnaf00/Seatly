// Real booking journeys through the browser against the running local stack (no mocks).
import { expect, test } from '@playwright/test'

const UNIQUE = Date.now().toString(36)

/**
 * Open the first event, hold the last available seat, and arrive at checkout.
 * @param {import('@playwright/test').Page} page
 * @param {string} name Synthetic customer name.
 * @returns {Promise<{ eventPath: string, seatId: string, bookingId: string }>} Where the seat was held.
 */
async function holdSeat(page, name) {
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

  await page.getByLabel('Name').fill(name)
  await page
    .getByLabel('Email')
    .fill(`${UNIQUE}.${name.toLowerCase().replace(/\s+/g, '.')}@example.test`)
  await page.getByRole('button', { name: 'Hold this seat' }).click()
  await expect(page).toHaveURL(/\/bookings\/[0-9a-f-]{36}\/checkout$/)
  await expect(page.getByRole('timer', { name: 'Hold time remaining' })).toBeVisible()
  const bookingId = new URL(page.url()).pathname.split('/')[2] ?? ''
  return { eventPath, seatId, bookingId }
}

test('a customer pays with the approving test card and receives a ticket', async ({ page }) => {
  await holdSeat(page, 'Ada Example')
  await page.getByLabel('Approve · tok_visa').check()
  await page.getByRole('button', { name: /^Pay / }).click()

  await expect(page).toHaveURL(/\/bookings\/[0-9a-f-]{36}$/)
  await expect(page.getByText('Confirmed', { exact: true }).first()).toBeVisible()
  await expect(page.locator('.ticket-card__ref')).toHaveText(/^TKT-[A-Z2-7]{20}$/)
  const qr = page.getByRole('img', { name: /Ticket QR code for TKT-/ })
  await expect(qr).toBeVisible()
  await expect
    .poll(() => qr.evaluate((img) => /** @type {HTMLImageElement} */ (img).naturalWidth))
    .toBeGreaterThan(0)
  await expect(page.getByRole('link', { name: 'Download SVG' })).toHaveAttribute(
    'download',
    /^TKT-.+\.svg$/,
  )
})

test('a declined test card releases the seat for someone else', async ({ page }) => {
  const { eventPath, seatId } = await holdSeat(page, 'Grace Example')
  await page.getByLabel('Decline · tok_decline').check()
  await page.getByRole('button', { name: /^Pay / }).click()

  await expect(page.getByText('Payment was declined. Your seat has been released.')).toBeVisible()
  await page.getByRole('link', { name: 'Choose another seat' }).click()
  await expect(page).toHaveURL(new RegExp(`${eventPath}$`))
  await expect(page.locator(`button[data-seat-id="${seatId}"]`)).toHaveAttribute(
    'data-state',
    'Available',
  )
})

test('My Tickets lists the bookings made in this tab with their live status', async ({ page }) => {
  const { bookingId } = await holdSeat(page, 'Linus Example')
  await page
    .getByRole('navigation', { name: 'Main navigation' })
    .getByRole('link', { name: 'My Tickets' })
    .click()

  await expect(page).toHaveURL(/\/my-tickets$/)
  const row = page.getByRole('listitem').filter({ hasText: bookingId })
  await expect(row).toBeVisible()
  await expect(row.getByText('Pending', { exact: true })).toBeVisible()
  await expect(row.getByText(/^Section .+ · Row .+ · Seat .+$/)).toBeVisible()
  await row.getByRole('link', { name: /Complete checkout/ }).click()
  await expect(page).toHaveURL(new RegExp(`/bookings/${bookingId}/checkout$`))
})
