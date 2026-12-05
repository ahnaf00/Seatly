<!-- Choose a synthetic payment outcome; the selection locks when checkout starts. -->
<script setup>
import { useId } from 'vue'
import { CreditCard, LockKeyhole } from '@lucide/vue'
/** @import { CardToken } from '@/types/booking.js' */

const props = defineProps({
  modelValue: { type: /** @type {import('vue').PropType<CardToken>} */ (String), required: true },
  locked: { type: Boolean, default: false },
})
const emit = defineEmits({
  'update:modelValue': (/** @type {CardToken} */ value) =>
    value === 'tok_visa' || value === 'tok_decline',
})
const group = useId()
/** @type {ReadonlyArray<{ label: string, token: CardToken }>} */
const cards = [
  { label: 'Test card · approves', token: 'tok_visa' },
  { label: 'Test card · declines', token: 'tok_decline' },
]
/** @param {CardToken} token */
function select(token) {
  if (!props.locked) emit('update:modelValue', token)
}
</script>

<template>
  <fieldset class="mock-card" :disabled="locked">
    <legend>Mock payment method</legend>
    <label
      v-for="card in cards"
      :key="card.token"
      class="mock-card__option"
      :class="{ 'mock-card__option--selected': modelValue === card.token }"
    >
      <CreditCard aria-hidden="true" :size="20" />
      <span>{{ card.label }}</span>
      <input
        type="radio"
        :name="group"
        :value="card.token"
        :checked="modelValue === card.token"
        @change="select(card.token)"
      />
    </label>
    <p class="mock-card__note">Demo payment. No real card is charged.</p>
    <p v-if="locked" class="mock-card__note">
      <LockKeyhole :size="14" aria-hidden="true" /> Card choice locked for this payment.
    </p>
  </fieldset>
</template>

<style scoped>
.mock-card {
  display: grid;
  gap: 0.6rem;
  padding: 0;
  margin: 0;
  border: 0;
}
.mock-card legend {
  margin-bottom: 0.7rem;
  color: var(--color-text);
  font-weight: 700;
}
.mock-card__option {
  display: flex;
  gap: 0.8rem;
  align-items: center;
  min-height: 3.1rem;
  padding: 0.75rem 1rem;
  border: 1px solid var(--color-border);
  border-radius: 0.55rem;
  cursor: pointer;
}
.mock-card__option--selected {
  border-color: currentColor;
  background: color-mix(in srgb, var(--color-accent) 9%, transparent);
}
.mock-card__option:focus-within {
  outline: 2px solid var(--color-text);
  outline-offset: 2px;
}
.mock-card__option span {
  flex: 1;
}
.mock-card__option input {
  margin: 0;
  width: 1.05rem;
  height: 1.05rem;
  accent-color: var(--color-text);
}
.mock-card:disabled label {
  cursor: default;
}
.mock-card__note {
  color: var(--color-muted);
  display: flex;
  gap: 0.4rem;
  align-items: center;
  margin: 0.25rem 0 0;
  font-size: 0.875rem;
}
</style>
