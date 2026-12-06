// Real booking journeys through the browser against the running local stack (no mocks).
import { expect, test } from '@playwright/test'
import { holdSeat } from './journeys.js'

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
