<!-- Checkout (FR-WEB-04, FR-WEB-05): mock card choice and an idempotent Pay action on the left;
     the order summary and the hold timer on the right. -->
<script setup>
import { computed, ref, watch } from 'vue'
import { useRouter } from 'vue-router'
import { ArrowLeft, ShieldCheck, TimerOff, TriangleAlert } from '@lucide/vue'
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

// Arriving here for a booking that is no longer pending (paid, failed or expired) shows its pass page.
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
  <div class="checkout-page">
    <section class="band">
      <div class="container band__inner">
        <RouterLink v-if="booking" :to="`/events/${booking.event_id}`" class="back-link"
          ><ArrowLeft :size="14" aria-hidden="true" /> Seat map</RouterLink
        >
        <RouterLink v-else to="/" class="back-link"
          ><ArrowLeft :size="14" aria-hidden="true" /> All events</RouterLink
        >
        <h1 v-if="hasAccess && booking" tabindex="-1">Checkout</h1>
        <h1 v-else-if="hasAccess" class="sr-only" tabindex="-1">Loading checkout</h1>
      </div>
    </section>

    <section class="band band--alt band--fill">
      <div class="container band__inner">
        <BaseEmptyState
          v-if="!hasAccess"
          :heading-level="1"
          tag="Other tab"
          title="This booking can only be viewed in the browser tab where it was made"
          message="For your security, the booking key stays in that tab. Start a new booking here if you need one."
        >
          <RouterLink to="/" class="btn">Browse events</RouterLink>
        </BaseEmptyState>

        <BaseErrorState v-else-if="error && !booking" :message="error" @retry="refresh()" />

        <div v-else-if="!booking" class="split" aria-busy="true">
          <div class="plate plate-pad checkout-page__skeleton"><div class="pulse" /></div>
          <div class="plate plate-pad checkout-page__skeleton"><div class="pulse" /></div>
        </div>

        <div v-else class="split">
          <section class="plate plate-pad checkout-page__pay" aria-labelledby="payment-heading">
            <div class="checkout-page__pay-head">
              <h2 id="payment-heading">Demo payment</h2>
              <span class="checkout-page__retry" tabindex="0" aria-describedby="retry-tip">
                <ShieldCheck :size="14" aria-hidden="true" />
                Safe retry protection on
                <span id="retry-tip" role="tooltip" class="checkout-page__tip">
                  This payment carries one fixed safety key. If the connection drops or you click
                  Pay twice, Seatly resends the same request, so you can never be charged twice.
                </span>
              </span>
            </div>

            <div v-if="finished" class="notice" role="alert">
              <TriangleAlert
                v-if="payment.outcome.value === 'declined'"
                :size="16"
                aria-hidden="true"
              />
              <TimerOff v-else :size="16" aria-hidden="true" />
              <div class="notice__body">
                <strong>{{
                  payment.outcome.value === 'declined' ? 'Payment declined' : 'Hold expired'
                }}</strong>
                <p>{{ payment.message.value }}</p>
                <div class="notice__actions">
                  <RouterLink :to="`/events/${booking.event_id}`" class="btn btn--signal btn--sm"
                    >Choose another seat</RouterLink
                  >
                  <RouterLink
                    :to="{ name: 'booking', params: { bookingId } }"
                    class="btn btn--secondary btn--sm"
                    >View booking status</RouterLink
                  >
                </div>
              </div>
            </div>

            <template v-else>
              <MockCardSelector v-model="card" :locked="payment.lockedCard.value !== null" />

              <div v-if="payment.retrying.value" class="notice" role="status">
                <span class="spinner" aria-hidden="true"></span>
                <div class="notice__body">
                  <strong>Retrying after a temporary error</strong>
                  <p>Resending the same payment request. You will not be charged twice.</p>
                </div>
              </div>
              <p v-else-if="payment.message.value" class="field-error" role="alert">
                {{ payment.message.value }}
              </p>

              <button
                type="button"
                class="btn btn--block checkout-page__pay-button"
                :disabled="payment.paying.value"
                @click="pay"
              >
                <span v-if="payment.paying.value" class="spinner" aria-hidden="true"></span>
                {{
                  payment.paying.value
                    ? 'Processing payment…'
                    : `Pay ${money(booking.amount_minor, booking.currency)}`
                }}
              </button>
            </template>
          </section>

          <aside
            class="plate plate-pad split__aside checkout-page__summary"
            aria-labelledby="summary-heading"
          >
            <div class="checkout-page__summary-head">
              <h2 id="summary-heading">Order summary</h2>
              <span v-if="payment.outcome.value === 'expired'" class="tag tag--signal"
                >Expired</span
              >
              <span v-else-if="payment.outcome.value === 'declined'" class="tag tag--signal"
                >Declined</span
              >
              <span v-else class="tag tag--lime">Hold active</span>
            </div>
            <CountdownRing
              v-if="!finished"
              :expires-at="booking.hold_expires_at"
              :started-at="booking.created_at"
              @expired="refresh()"
            />
            <OrderSummary :booking="booking" :seat="seatName || 'Finding your seat…'" />
          </aside>
        </div>
      </div>
    </section>
  </div>
</template>

<style scoped>
.checkout-page {
  display: flex;
  flex: 1;
  flex-direction: column;
}
.checkout-page__pay,
.checkout-page__summary {
  display: grid;
  gap: 1rem;
}
.checkout-page__pay-head,
.checkout-page__summary-head {
  display: flex;
  flex-wrap: wrap;
  justify-content: space-between;
  align-items: center;
  gap: 0.625rem;
}
.checkout-page__pay h2,
.checkout-page__summary h2 {
  color: var(--cream);
  font-size: 1.125rem;
}
.checkout-page__retry {
  position: relative;
  display: inline-flex;
  align-items: center;
  gap: 0.375rem;
  padding: 0.25rem 0.5625rem;
  border-radius: var(--radius);
  background: var(--plate-well);
  color: var(--lime);
  box-shadow: var(--chamfer-lime);
  font: 700 0.75rem/1.3 var(--font-mono);
  text-transform: uppercase;
  cursor: help;
}
.checkout-page__tip {
  position: absolute;
  z-index: 30;
  bottom: calc(100% + 0.5rem);
  right: 0;
  width: min(16.25rem, calc(100vw - 3rem));
  padding: 0.625rem 0.75rem;
  border-radius: var(--radius);
  background: #111111;
  color: var(--cream);
  box-shadow: var(--chamfer-lime);
  font: 400 0.75rem/1.45 var(--font-sans);
  text-transform: none;
  opacity: 0;
  visibility: hidden;
  transition: opacity var(--motion);
  pointer-events: none;
}
.checkout-page__retry:hover .checkout-page__tip,
.checkout-page__retry:focus-visible .checkout-page__tip {
  opacity: 1;
  visibility: visible;
}
.checkout-page__pay-button {
  min-height: 3rem;
  font-size: 0.875rem;
}
.checkout-page__skeleton .pulse {
  min-height: 16rem;
}
</style>
