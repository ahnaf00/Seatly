<!-- Choose a synthetic payment outcome as two selectable tiles; the choice locks when checkout
     starts. Native radio buttons keep it keyboard- and screen-reader-friendly. -->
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
/** @type {ReadonlyArray<{ label: string, hint: string, tag: string, token: CardToken }>} */
const cards = [
  {
    label: 'Approve · tok_visa',
    hint: 'Authorises the mock charge',
    tag: 'Pass',
    token: 'tok_visa',
  },
  {
    label: 'Decline · tok_decline',
    hint: 'Simulates a declined payment (402)',
    tag: '402',
    token: 'tok_decline',
  },
]
/** @param {CardToken} token */
function select(token) {
  if (!props.locked) emit('update:modelValue', token)
}
</script>

<template>
  <fieldset class="mock-card" :disabled="locked">
    <legend class="sr-only">Mock payment method</legend>
    <label
      v-for="card in cards"
      :key="card.token"
      class="mock-card__option"
      :data-token="card.token"
      :class="{ 'mock-card__option--selected': modelValue === card.token }"
    >
      <input
        class="mock-card__input"
        type="radio"
        :name="group"
        :value="card.token"
        :checked="modelValue === card.token"
        @change="select(card.token)"
      />
      <CreditCard class="mock-card__icon" aria-hidden="true" :size="18" />
      <span class="mock-card__text">
        <span class="etch mock-card__label">{{ card.label }}</span>
        <span class="mock-card__hint">{{ card.hint }}</span>
      </span>
      <span class="tag" :class="card.token === 'tok_visa' ? 'tag--lime' : 'tag--signal'">{{
        card.tag
      }}</span>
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
  gap: 0.625rem;
  padding: 0;
  margin: 0;
  border: 0;
  min-width: 0;
}
.mock-card__option {
  position: relative;
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-height: 3.5rem;
  padding: 0.875rem 1rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  color: var(--cream);
  box-shadow: var(--chamfer);
  cursor: pointer;
  transition:
    box-shadow var(--motion),
    background-color var(--motion);
}
/* The native radio covers the whole tile, invisible but clickable and focusable. */
.mock-card__input {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 100%;
  margin: 0;
  opacity: 0;
  cursor: inherit;
}
.mock-card__option:hover {
  box-shadow: var(--chamfer-strong);
}
.mock-card__option--selected,
.mock-card__option--selected:hover {
  background: var(--lime-wash);
  box-shadow: var(--chamfer-lime);
}
.mock-card__option:has(input:focus-visible) {
  outline: 2px solid var(--lime);
  outline-offset: 2px;
}
.mock-card__icon {
  flex: none;
  color: var(--lime);
}
[data-token='tok_decline'] .mock-card__icon {
  color: var(--signal);
}
.mock-card__text {
  display: grid;
  flex: 1;
  gap: 0.125rem;
}
.mock-card__label {
  font-size: 0.875rem;
  text-transform: none;
}
.mock-card__hint {
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.mock-card:disabled .mock-card__option {
  cursor: default;
  opacity: 0.6;
}
.mock-card:disabled .mock-card__option--selected {
  opacity: 1;
}
.mock-card__note {
  display: flex;
  align-items: center;
  gap: 0.4rem;
  color: var(--cream-muted);
  font-size: 0.8125rem;
}
</style>
