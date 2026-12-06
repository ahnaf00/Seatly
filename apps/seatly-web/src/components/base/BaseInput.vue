<!-- A labelled text input with a character counter and an inline, screen-reader-linked error. -->
<script setup>
import { computed, useId } from 'vue'

const model = defineModel({ type: String, required: true })
const props = defineProps({
  label: { type: String, required: true },
  type: { type: String, default: 'text' },
  autocomplete: { type: String, default: 'off' },
  placeholder: { type: String, default: '' },
  maxlength: { type: Number, default: undefined },
  disabled: { type: Boolean, default: false },
  error: { type: /** @type {import('vue').PropType<string | null>} */ (String), default: null },
})
const emit = defineEmits({ blur: () => true })
const id = useId()

// The counter turns to the signal colour in the last 10% before the limit.
const nearLimit = computed(
  () => props.maxlength !== undefined && model.value.length >= props.maxlength * 0.9,
)
const describedBy = computed(
  () =>
    [props.maxlength !== undefined ? `${id}-count` : '', props.error ? `${id}-error` : '']
      .filter(Boolean)
      .join(' ') || undefined,
)
</script>

<template>
  <div class="field">
    <div class="field__label">
      <label :for="id">{{ label }}</label>
      <span
        v-if="maxlength !== undefined"
        :id="`${id}-count`"
        class="base-input__count mono"
        :class="{ 'base-input__count--limit': nearLimit || error }"
        >{{ model.length }}/{{ maxlength }}<span class="sr-only"> characters</span></span
      >
    </div>
    <input
      :id="id"
      v-model.trim="model"
      class="input"
      :type="type"
      :autocomplete="autocomplete"
      :placeholder="placeholder"
      :maxlength="maxlength"
      :disabled="disabled"
      :aria-invalid="error ? 'true' : 'false'"
      :aria-describedby="describedBy"
      @blur="emit('blur')"
    />
    <p v-if="error" :id="`${id}-error`" class="field-error">{{ error }}</p>
  </div>
</template>

<style scoped>
.base-input__count {
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.base-input__count--limit {
  color: var(--signal);
}
</style>
