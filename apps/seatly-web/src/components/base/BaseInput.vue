<!-- A labelled text input with an inline, screen-reader-linked error message. -->
<script setup>
import { useId } from 'vue'

const model = defineModel({ type: String, required: true })
defineProps({
  label: { type: String, required: true },
  type: { type: String, default: 'text' },
  autocomplete: { type: String, default: 'off' },
  placeholder: { type: String, default: '' },
  maxlength: { type: Number, default: undefined },
  error: { type: /** @type {import('vue').PropType<string | null>} */ (String), default: null },
})
const emit = defineEmits({ blur: () => true })
const id = useId()
</script>

<template>
  <div class="base-input">
    <label :for="id">{{ label }}</label>
    <input
      :id="id"
      v-model.trim="model"
      :type="type"
      :autocomplete="autocomplete"
      :placeholder="placeholder"
      :maxlength="maxlength"
      :aria-invalid="error ? 'true' : 'false'"
      :aria-describedby="error ? `${id}-error` : undefined"
      @blur="emit('blur')"
    />
    <p v-if="error" :id="`${id}-error`" class="field-error">{{ error }}</p>
  </div>
</template>

<style scoped>
.base-input {
  display: grid;
  gap: 0.35rem;
}
.base-input label {
  font-weight: 650;
  font-size: 0.92rem;
}
.base-input input {
  min-height: 2.75rem;
  padding: 0.55rem 0.8rem;
  border: 1px solid var(--color-border-strong);
  border-radius: var(--radius-sm);
  background: var(--color-surface);
  transition: border-color var(--motion);
}
.base-input input::placeholder {
  color: var(--color-muted);
  opacity: 0.8;
}
.base-input input:hover {
  border-color: var(--color-text);
}
.base-input input[aria-invalid='true'] {
  border-color: var(--color-danger);
}
</style>
