// Gate demonstration for #660611. This test fails on purpose to show that Jenkins
// stops a bad candidate at the Tests stage. Throwaway branch only: never merge it.
import { expect, test } from 'vitest'

test('gate demonstration: known bad candidate', () => {
  expect('known bad candidate').toBe('good candidate')
})
