// Exercise venue-derived ordering, single-seat selection, and keyboard focus.
import { mount } from '@vue/test-utils'
import { afterEach, describe, expect, it } from 'vitest'
import SeatMap from '@/components/seats/SeatMap.vue'

/** @type {import('@/types/seat.js').Seat[]} */
const seats = [
  { id: 4, section: 'Balcony', row_label: 'A', seat_number: '2', availability: 'AVAILABLE' },
  { id: 3, section: 'Arena', row_label: '10', seat_number: '1', availability: 'HELD' },
  { id: 2, section: 'Arena', row_label: '2', seat_number: '10', availability: 'SOLD' },
  { id: 1, section: 'Arena', row_label: '2', seat_number: '2', availability: 'AVAILABLE' },
]
const props = { seats, selectedId: null, price: 'SGD 24.00' }

describe('SeatMap', () => {
  afterEach(() => document.body.replaceChildren())

  it('orders sections, rows, and seat labels numerically from the inventory', () => {
    const wrapper = mount(SeatMap, { props })
    expect(
      wrapper.findAll('[role="rowgroup"]').map((node) => node.attributes('aria-label')),
    ).toEqual(['Section Arena', 'Section Balcony'])
    expect(wrapper.findAll('button').map((node) => node.attributes('data-seat-id'))).toEqual([
      '1',
      '2',
      '3',
      '4',
    ])
    expect(wrapper.findAll('button[tabindex="0"]')).toHaveLength(1)
    wrapper.unmount()
  })

  it('emits the selected numeric ID only for an available seat', async () => {
    const wrapper = mount(SeatMap, { props })
    await wrapper.get('[data-seat-id="1"]').trigger('click')
    await wrapper.get('[data-seat-id="2"]').trigger('click')
    await wrapper.get('[data-seat-id="3"]').trigger('click')
    expect(wrapper.emitted('select')).toEqual([[1]])
    await wrapper.setProps({ selectedId: 1 })
    expect(wrapper.get('[data-seat-id="1"]').attributes('aria-pressed')).toBe('true')
    expect(wrapper.get('[data-seat-id="2"]').attributes('aria-disabled')).toBe('true')
    wrapper.unmount()
  })

  it('moves focus across uneven rows, exposes unavailable status, and selects with the keyboard', async () => {
    const wrapper = mount(SeatMap, { props, attachTo: document.body })
    const first = wrapper.get('[data-seat-id="1"]')
    const sold = wrapper.get('[data-seat-id="2"]')
    const held = wrapper.get('[data-seat-id="3"]')
    const balcony = wrapper.get('[data-seat-id="4"]')
    await first.trigger('keydown', { key: 'ArrowRight' })
    expect(document.activeElement).toBe(sold.element)
    expect(sold.attributes('tabindex')).toBe('0')
    expect(wrapper.get('[role="tooltip"]').text()).toContain('SGD 24.00')
    await sold.trigger('keydown', { key: 'Enter' })
    await sold.trigger('keydown', { key: 'ArrowDown' })
    expect(document.activeElement).toBe(held.element)
    await held.trigger('keydown', { key: 'ArrowDown' })
    expect(document.activeElement).toBe(balcony.element)
    await balcony.trigger('keydown', { key: ' ' })
    expect(wrapper.emitted('select')).toEqual([[4]])
    await balcony.trigger('keydown', { key: 'Escape' })
    expect(wrapper.find('[role="tooltip"]').exists()).toBe(false)
    wrapper.unmount()
  })
})
