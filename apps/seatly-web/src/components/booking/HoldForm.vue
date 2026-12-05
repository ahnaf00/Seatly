<!-- Collects a synthetic name and email, validates them inline, and asks to hold the seat. -->
<script setup>
import { computed, reactive, ref } from 'vue'
import { LoaderCircle } from '@lucide/vue'
import BaseInput from '@/components/base/BaseInput.vue'

// Limits mirror booking-service validation, so the server never rejects what we accept.
const NAME_MAX = 120
const EMAIL_MAX = 254
const EMAIL_PATTERN = /^[^\s@]+@[^\s@]+\.[^\s@]+$/

defineProps({
  disabled: { type: Boolean, default: false },
  submitting: { type: Boolean, default: false },
  error: { type: /** @type {import('vue').PropType<string | null>} */ (String), default: null },
})
const emit = defineEmits({
  submit: (/** @type {{ name: string, email: string }} */ value) =>
    typeof value.name === 'string' && typeof value.email === 'string',
})

const form = reactive({ name: '', email: '' })
const touched = reactive({ name: false, email: false })
const attempted = ref(false)

const errors = computed(() => ({
  name: !form.name
    ? 'Enter a name.'
    : form.name.length > NAME_MAX
      ? 'Use 120 characters or fewer.'
      : null,
  email: !form.email
    ? 'Enter an email address.'
    : form.email.length > EMAIL_MAX || !EMAIL_PATTERN.test(form.email)
      ? 'Enter an email like ada@example.test.'
      : null,
}))

/** @param {'name' | 'email'} field */
function visibleError(field) {
  return attempted.value || touched[field] ? errors.value[field] : null
}

function submit() {
  attempted.value = true
  if (errors.value.name || errors.value.email) return
  emit('submit', { name: form.name, email: form.email })
}
</script>

<template>
  <form class="hold-form" novalidate @submit.prevent="submit">
    <BaseInput
      v-model="form.name"
      label="Name"
      autocomplete="name"
      placeholder="Ada Example"
      :maxlength="NAME_MAX"
      :error="visibleError('name')"
      @blur="touched.name = true"
    />
    <BaseInput
      v-model="form.email"
      label="Email"
      type="email"
      autocomplete="email"
      placeholder="ada@example.test"
      :maxlength="EMAIL_MAX"
      :error="visibleError('email')"
      @blur="touched.email = true"
    />
    <p class="muted hold-form__note">
      Demo only: use made-up details. Seatly runs on synthetic data.
    </p>
    <p v-if="error" class="field-error" role="alert">{{ error }}</p>
    <button type="submit" class="button" :disabled="disabled || submitting">
      <LoaderCircle v-if="submitting" class="hold-form__spinner" :size="18" aria-hidden="true" />
      {{ submitting ? 'Holding your seat…' : 'Hold this seat' }}
    </button>
  </form>
</template>

<style scoped>
.hold-form {
  display: grid;
  gap: var(--space-3);
}
.hold-form__note {
  font-size: 0.85rem;
}
.hold-form__spinner {
  animation: spin 900ms linear infinite;
}
@keyframes spin {
  to {
    transform: rotate(1turn);
  }
}
</style>
