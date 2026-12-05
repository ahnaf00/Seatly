// Verify that synthetic payment choices lock once an idempotent checkout starts.
import { mount } from '@vue/test-utils'
import { describe, expect, it } from 'vitest'
import MockCardSelector from '@/components/booking/MockCardSelector.vue'

describe('mock card selector', () => {
  it('offers both labelled test outcomes and emits the chosen token', async () => {
    const box = mount(MockCardSelector, { props: { modelValue: 'tok_visa' } })
    expect(box.text()).toContain('Demo payment. No real card is charged.')
    expect(box.get('input[value=tok_visa]').element).toHaveProperty('checked', true)
    await box.get('input[value=tok_decline]').setValue()
    expect(box.emitted('update:modelValue')).toEqual([['tok_decline']])
  })
  it('keeps the saved choice even when a change event reaches a locked selector', async () => {
    const box = mount(MockCardSelector, { props: { modelValue: 'tok_decline', locked: true } })
    expect(box.get('fieldset').element.disabled).toBe(true)
    await box.get('input[value=tok_visa]').trigger('change')
    expect(box.emitted('update:modelValue')).toBeUndefined()
    expect(box.get('input[value=tok_decline]').element).toHaveProperty('checked', true)
  })
})
