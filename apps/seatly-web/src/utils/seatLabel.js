// Human-readable seat names, used by the seat map, summary, checkout and ticket.
/** @import { Seat } from '@/types/seat.js' */

/**
 * @param {Pick<Seat, 'section' | 'row_label' | 'seat_number'>} seat
 * @returns {string} For example "Section A · Row 3 · Seat 7".
 */
export function seatLabel(seat) {
  return `Section ${seat.section} · Row ${seat.row_label} · Seat ${seat.seat_number}`
}
