<!-- Checkout: order summary, hold countdown, mock card choice and an idempotent Pay action. -->
<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { LoaderCircle, ShieldCheck } from '@lucide/vue'
import OrderSummary from '@/components/booking/OrderSummary.vue'
import CountdownRing from '@/components/booking/CountdownRing.vue'
import MockCardSelector from '@/components/booking/MockCardSelector.vue'
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import { useBooking } from '@/composables/useBooking.js'
import { useCheckout } from '@/composables/useCheckout.js'
import { money } from '@/utils/money.js'

/** @import { CardToken } from '@/types/booking.js' */

const props = defineProps({ bookingId: { type: String, required: true } })
const router = useRouter()
const { hasAccess, booking, seatName, error, refresh } = useBooking(props.bookingId)
const payment = useCheckout(props.bookingId)

/** @type {import('vue').Ref<CardToken>} */
const card = ref(payment.lockedCard.value ?? 'tok_visa')
const finished = computed(() => ['declined', 'expired'].includes(payment.outcome.value))

// Arriving here for a booking that is no longer pending (paid, failed or expired) shows its status page.
watch(
  () => booking.value?.status,
  (status) => {
    if (status && status !== 'PENDING' && payment.outcome.value === 'idle') {
      void router.replace({ name: 'booking', params: { bookingId: props.bookingId } })
    }
  },
)

async function pay() {
  const confirmed = await payment.pay(card.value)
  if (confirmed) await router.push({ name: 'booking', params: { bookingId: props.bookingId } })
}
</script>

<template>
  <div class="container checkout-page">
    <BaseEmptyState
      v-if="!hasAccess"
      :heading-level="1"
      title="This booking can only be viewed in the browser tab where it was made"
      message="For your security, the booking key stays in that tab. Start a new booking here if you need one."
    >
      <RouterLink to="/" class="button">Browse events</RouterLink>
    </BaseEmptyState>

    <BaseErrorState v-else-if="error && !booking" :message="error" @retry="refresh()" />

    <div v-else-if="!booking" class="checkout-page__loading" aria-busy="true">
      <h1 class="sr-only" tabindex="-1">Loading checkout</h1>
      <div class="skeleton checkout-page__skeleton" />
    </div>

    <template v-else>
      <div class="checkout-page__heading">
        <h1 tabindex="-1">Checkout</h1>
        <CountdownRing
          v-if="!finished"
          :expires-at="booking.hold_expires_at"
          :started-at="booking.created_at"
          @expired="refresh()"
        />
      </div>

      <div class="checkout-page__layout">
        <OrderSummary :booking="booking" :seat="seatName || 'Finding your seat…'" />

        <section class="checkout-page__pay panel" aria-labelledby="payment-heading">
          <h2 id="payment-heading">Payment</h2>

          <div v-if="finished" class="checkout-page__result" role="alert">
            <p>{{ payment.message.value }}</p>
            <RouterLink :to="`/events/${booking.event_id}`" class="button"
              >Choose another seat</RouterLink
            >
            <RouterLink
              :to="{ name: 'booking', params: { bookingId } }"
              class="button button--secondary"
            >
              View booking status
            </RouterLink>
          </div>

          <template v-else>
            <MockCardSelector v-model="card" :locked="payment.lockedCard.value !== null" />
            <p v-if="payment.message.value" class="field-error" role="alert">
              {{ payment.message.value }}
            </p>
            <button
              type="button"
              class="button checkout-page__pay-button"
              :disabled="payment.paying.value"
              @click="pay"
            >
              <LoaderCircle
                v-if="payment.paying.value"
                class="checkout-page__spinner"
                :size="18"
                aria-hidden="true"
              />
              <ShieldCheck v-else :size="18" aria-hidden="true" />
              {{
                payment.paying.value
                  ? 'Processing payment…'
                  : `Pay ${money(booking.amount_minor, booking.currency)}`
              }}
            </button>
          </template>
        </section>
      </div>
    </template>
  </div>
</template>

<style scoped>
.checkout-page {
  display: grid;
  gap: clamp(1.4rem, 3vw, 2.2rem);
  padding-block: clamp(1.6rem, 3.5vw, 3rem) clamp(2.5rem, 5vw, 4.5rem);
}
.checkout-page__heading {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 1rem;
}
.checkout-page__layout {
  display: grid;
  gap: clamp(1rem, 2.5vw, 2rem);
  align-items: start;
}
.checkout-page__pay {
  display: grid;
  gap: var(--space-3);
}
.checkout-page__pay h2 {
  font-size: clamp(1.4rem, 2.4vw, 1.8rem);
}
.checkout-page__pay-button {
  width: 100%;
  min-height: 3.1rem;
  font-size: 1rem;
}
.checkout-page__result {
  display: grid;
  gap: var(--space-3);
  justify-items: start;
}
.checkout-page__result p {
  color: var(--color-danger);
  font-weight: 650;
}
.checkout-page__skeleton {
  min-height: 20rem;
}
.checkout-page__spinner {
  animation: spin 900ms linear infinite;
}
@keyframes spin {
  to {
    transform: rotate(1turn);
  }
}
@media (min-width: 56rem) {
  .checkout-page__layout {
    grid-template-columns: minmax(0, 1.1fr) minmax(0, 1fr);
  }
}
</style>
