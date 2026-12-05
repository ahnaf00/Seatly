// Derive the auditorium layout from the venue's seat labels.
/** @typedef {import('@/types/seat.js').Seat} Seat */
/** @typedef {{ label: string, seats: Seat[] }} SeatRow */

const labels = new Intl.Collator(undefined, { numeric: true })

/**
 * Group seats into ordered sections and rows without changing the API response.
 * @param {Seat[]} seats Available inventory from the event service.
 * @returns {{ label: string, rows: SeatRow[], columns: number }[]} Venue layout.
 */
export function seatLayout(seats) {
  /** @type {Map<string, Map<string, Seat[]>>} */
  const sections = new Map()
  for (const seat of seats) {
    /** @type {Map<string, Seat[]>} */
    const rows = sections.get(seat.section) ?? new Map()
    const row = rows.get(seat.row_label) ?? []
    row.push(seat)
    rows.set(seat.row_label, row)
    sections.set(seat.section, rows)
  }
  return Array.from(sections, ([label, rows]) => {
    const ordered = Array.from(rows, ([rowLabel, row]) => ({
      label: rowLabel,
      seats: row.sort((a, b) => labels.compare(a.seat_number, b.seat_number)),
    })).sort((a, b) => labels.compare(a.label, b.label))
    return {
      label,
      rows: ordered,
      columns: ordered.reduce((max, row) => Math.max(max, row.seats.length), 0),
    }
  }).sort((a, b) => labels.compare(a.label, b.label))
}

/**
 * Find the next focus target, retaining the closest column across uneven rows.
 * @param {SeatRow[]} rows Displayed rows in visual order.
 * @param {number} id Currently focused seat ID.
 * @param {string} key Keyboard navigation key.
 * @returns {Seat | undefined} Target seat, if the key applies.
 */
export function adjacentSeat(rows, id, key) {
  const rowIndex = rows.findIndex(({ seats }) => seats.some((seat) => seat.id === id))
  const row = rows[rowIndex]
  if (!row) return
  const col = row.seats.findIndex((seat) => seat.id === id)
  if (key === 'ArrowLeft') return row.seats[Math.max(0, col - 1)]
  if (key === 'ArrowRight') return row.seats[Math.min(row.seats.length - 1, col + 1)]
  if (key === 'Home') return row.seats[0]
  if (key === 'End') return row.seats[row.seats.length - 1]
  if (key === 'ArrowUp' || key === 'ArrowDown') {
    const other = rows[rowIndex + (key === 'ArrowUp' ? -1 : 1)] ?? row
    return other.seats[Math.min(other.seats.length - 1, col)]
  }
}
