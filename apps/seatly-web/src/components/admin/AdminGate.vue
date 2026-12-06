<!-- Token gate for the Admin Control Center (FR-ADM-07). The token is checked against both admin
     APIs and kept only in this tab's sessionStorage; the field is a password field. -->
<script setup>
import { computed, ref } from 'vue'
import { CircleAlert, CircleCheck } from '@lucide/vue'
import { useAdminSessionStore } from '@/stores/adminSession.store.js'

const session = useAdminSessionStore()
const token = ref('')
const submitting = ref(false)
/** @type {import('vue').Ref<string | null>} */
const fieldError = ref(null)

const notices = {
  rejected: {
    title: 'Token rejected',
    text: 'That admin token was not accepted (401). Check it and try again.',
  },
  disabled: {
    title: 'Admin API is disabled on this environment',
    text: 'The services have no admin token configured (503). Set ADMIN_API_TOKEN and restart them.',
  },
  unreachable: {
    title: 'Admin API unreachable',
    text: 'Seatly could not be reached. Check that the services are running.',
  },
  failed: {
    title: 'Sign-in failed',
    text: 'The admin API returned an unexpected error. Try again in a moment.',
  },
  'signed-out': { title: 'Signed out', text: 'The admin token was removed from this tab.' },
}
const notice = computed(() => (session.notice ? notices[session.notice] : null))

async function submit() {
  const candidate = token.value.trim()
  fieldError.value = candidate ? null : 'Enter the admin token.'
  if (!candidate || submitting.value) return
  submitting.value = true
  const ok = await session.signIn(candidate)
  submitting.value = false
  token.value = ''
  if (!ok) document.getElementById('admin-token')?.focus()
}
</script>

<template>
  <div class="admin-gate plate plate-pad">
    <div>
      <span class="micro-label admin-gate__kicker">Admin access</span>
      <h1 tabindex="-1">Admin Control Center</h1>
      <p class="muted admin-gate__lede">
        Sign in with the admin token to inspect inventory, orders and service status.
      </p>
    </div>

    <div
      v-if="notice"
      class="notice"
      :class="{ 'notice--lime': session.notice === 'signed-out' }"
      :role="session.notice === 'signed-out' ? 'status' : 'alert'"
    >
      <CircleCheck v-if="session.notice === 'signed-out'" :size="16" aria-hidden="true" />
      <CircleAlert v-else :size="16" aria-hidden="true" />
      <div class="notice__body">
        <strong>{{ notice.title }}</strong>
        <p>{{ notice.text }}</p>
      </div>
    </div>

    <form class="admin-gate__form" novalidate @submit.prevent="submit">
      <div class="field">
        <div class="field__label"><label for="admin-token">Admin token</label></div>
        <input
          id="admin-token"
          v-model="token"
          class="input mono"
          type="password"
          autocomplete="off"
          spellcheck="false"
          :aria-invalid="fieldError ? 'true' : 'false'"
          :aria-describedby="fieldError ? 'admin-token-error' : 'admin-token-hint'"
        />
        <p v-if="fieldError" id="admin-token-error" class="field-error">{{ fieldError }}</p>
        <p v-else id="admin-token-hint" class="field__hint">
          Kept only in this browser tab and sent only to the admin API.
        </p>
      </div>
      <button type="submit" class="btn btn--block" :disabled="submitting">
        <span v-if="submitting" class="spinner" aria-hidden="true"></span>
        {{ submitting ? 'Checking token…' : 'Sign in' }}
      </button>
    </form>
  </div>
</template>

<style scoped>
.admin-gate {
  display: grid;
  gap: 1rem;
  width: min(100%, 27.5rem);
  margin: 1rem auto;
}
.admin-gate__kicker {
  margin-bottom: 0.375rem;
  color: var(--lime);
}
.admin-gate h1 {
  color: var(--cream);
  font-size: 1.375rem;
}
.admin-gate__lede {
  margin-top: 0.25rem;
  font-size: 0.875rem;
}
.admin-gate__form {
  display: grid;
  gap: 0.875rem;
}
</style>
