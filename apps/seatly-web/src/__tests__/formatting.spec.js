// Money, date and seat-label formatting, plus deterministic poster art.
import { describe, expect, it } from 'vitest'
import { money } from '@/utils/money.js'
import { datetime } from '@/utils/datetime.js'
import { seatLabel } from '@/utils/seatLabel.js'
import { posterArt } from '@/utils/posterArt.js'

describe('money', () => {
  it('converts minor units using the currency’s own decimal places', () => {
    expect(money(2400, 'SGD', 'en-US')).toMatch(/^SGD\s24\.00$/)
    expect(money(5, 'SGD', 'en-US')).toMatch(/^SGD\s0\.05$/)
    expect(money(1500, 'JPY', 'en-US')).toBe('¥1,500')
  })
})

describe('datetime', () => {
  it('shows the instant in the requested zone with its abbreviation', () => {
    const text = datetime('2027-01-08T19:00:00.000000Z', 'en-GB', 'Asia/Singapore')
    expect(text).toContain('Sat')
    expect(text).toContain('9 Jan 2027')
    expect(text).toMatch(/03:00|3:00/)
    expect(text).toMatch(/GMT\+8|SGT/)
  })
})

describe('seatLabel', () => {
  it('names section, row and seat', () => {
    expect(seatLabel({ section: 'A', row_label: '3', seat_number: '7' })).toBe(
      'Section A · Row 3 · Seat 7',
    )
  })
})

describe('posterArt', () => {
  it('returns the same art for the same event and varies between events', () => {
    expect(posterArt(1)).toEqual(posterArt(1))
    const motifs = [1, 2, 3].map((id) => posterArt(id).motif)
    expect(new Set(motifs).size).toBe(3)
    expect(posterArt(4).motif).toBe(posterArt(1).motif)
    expect(posterArt(4)).not.toEqual(posterArt(1))
  })
})
