<!-- Order inspector (FR-ADM-06): one booking's lifecycle and its confirmation outbox state. Shows
     the correlation ID only when one was recorded; otherwise says so plainly. -->
<script setup>
import { computed } from 'vue'
import BookingStatusBadge from '@/components/booking/BookingStatusBadge.vue'
import BaseErrorState from '@/components/base/BaseErrorState.vue'
import { getAdminBooking } from '@/api/admin.api.js'
import { useAdminRequest } from '@/composables/useAdminRequest.js'
import { datetime } from '@/utils/datetime.js'
import { money } from '@/utils/money.js'

const props = defineProps({
  bookingId: { type: String, required: true },
  seat: { type: String, default: '' },
})
const detail = useAdminRequest((token, signal) => getAdminBooking(props.bookingId, token, signal))

const PAYMENT = {
  APPROVED: 'Approved',
  DECLINED: 'Declined',
  VOIDED: 'Voided (hold lost after payment)',
}

/** @typedef {'done' | 'waiting' | 'stopped' | 'none'} StepState */

const steps = computed(() => {
  const booking = detail.data.value
  if (!booking) return []
  const outbox = booking.outbox
  const confirmed = booking.status === 'CONFIRMED'
  const pending = booking.status === 'PENDING'
  /** @type {{ title: string, meta: string, state: StepState }[]} */
  return [
    { title: 'Created', meta: datetime(booking.created_at), state: 'done' },
    {
      title: 'Hold expiry',
      meta: `${confirmed ? 'Paid before' : pending ? 'Expires' : 'Expired or released at'} ${datetime(booking.hold_expires_at)}`,
      state: confirmed ? 'done' : pending ? 'waiting' : 'stopped',
    },
    {
      title: 'Payment',
      meta: booking.payment_status ? PAYMENT[booking.payment_status] : 'Not attempted',
      state:
        booking.payment_status === 'APPROVED'
          ? 'done'
          : booking.payment_status
            ? 'stopped'
            : 'none',
    },
    {
      title: 'Confirmed',
      meta: booking.confirmed_at ? datetime(booking.confirmed_at) : 'Not confirmed',
      state: booking.confirmed_at ? 'done' : 'none',
    },
    {
      title: 'Ticket published',
      meta: outbox?.published_at
        ? `${datetime(outbox.published_at)} · ${outbox.attempts} ${outbox.attempts === 1 ? 'attempt' : 'attempts'}`
        : outbox
          ? `Queued · ${outbox.attempts} ${outbox.attempts === 1 ? 'attempt' : 'attempts'} so far`
          : 'Not published',
      state: outbox?.published_at ? 'done' : outbox ? 'waiting' : 'none',
    },
  ]
})
</script>

<template>
  <BaseErrorState
    v-if="detail.error.value"
    :message="detail.error.value"
    @retry="detail.refresh()"
  />
  <p v-else-if="!detail.data.value" class="muted" role="status">Loading booking…</p>
  <template v-else>
    <div class="plate-well inspector__facts">
      <dl class="kv">
        <div>
          <dt>Event</dt>
          <dd>{{ detail.data.value.event_title }}</dd>
        </div>
        <div>
          <dt>Status</dt>
          <dd><BookingStatusBadge :status="detail.data.value.status" /></dd>
        </div>
        <div>
          <dt>Seat</dt>
          <dd class="etch inspector__seat">{{ seat || `Seat ID ${detail.data.value.seat_id}` }}</dd>
        </div>
        <div>
          <dt>Amount</dt>
          <dd class="etch">
            {{ money(detail.data.value.amount_minor, detail.data.value.currency) }}
          </dd>
        </div>
        <div>
          <dt>Customer email</dt>
          <dd class="mono">{{ detail.data.value.customer_email_masked }}</dd>
        </div>
        <div>
          <dt>Last updated</dt>
          <dd>{{ datetime(detail.data.value.updated_at) }}</dd>
        </div>
      </dl>
    </div>

    <section aria-labelledby="lifecycle-heading">
      <h3 id="lifecycle-heading" class="inspector__heading">Lifecycle</h3>
      <ol class="inspector__timeline">
        <li v-for="step in steps" :key="step.title" :data-state="step.state">
          <span class="inspector__dot" aria-hidden="true"></span>
          <strong>{{ step.title }}</strong>
          <span class="muted">{{ step.meta }}</span>
        </li>
      </ol>
    </section>

    <div
      class="plate-well inspector__correlation"
      :class="{ 'cut-signal': !detail.data.value.outbox?.correlation_id }"
    >
      <span class="inspector__label">Correlation ID</span>
      <p v-if="detail.data.value.outbox?.correlation_id" class="mono inspector__correlation-id">
        {{ detail.data.value.outbox.correlation_id }}
      </p>
      <p v-else class="muted">No correlation ID recorded. Search logs by booking ID.</p>
    </div>
  </template>
</template>

<style scoped>
.inspector__facts {
  padding: 0.875rem;
}
.inspector__seat {
  color: var(--lime);
}
.inspector__heading {
  margin-bottom: 0.75rem;
  color: var(--cream);
  font-size: 1rem;
}
.inspector__timeline {
  margin: 0;
  padding: 0;
  list-style: none;
}
.inspector__timeline li {
  position: relative;
  display: grid;
  gap: 0.125rem;
  margin-left: 0.375rem;
  padding: 0 0 0.875rem 1.375rem;
  border-left: 2px solid rgb(243 238 221 / 0.2);
  font-size: 0.875rem;
}
.inspector__timeline li:last-child {
  border-left-color: transparent;
  padding-bottom: 0;
}
.inspector__timeline .muted {
  font-size: 0.75rem;
}
.inspector__dot {
  position: absolute;
  top: 0.1875rem;
  left: -0.375rem;
  width: 0.625rem;
  height: 0.625rem;
  border-radius: var(--radius-sm);
  background: var(--plate-well);
  box-shadow: var(--chamfer-strong);
}
[data-state='done'] .inspector__dot {
  background: var(--lime);
  box-shadow: none;
}
[data-state='waiting'] .inspector__dot {
  background: var(--cream);
  box-shadow: none;
}
[data-state='stopped'] .inspector__dot {
  background: var(--signal);
  box-shadow: none;
}
.inspector__correlation {
  display: grid;
  gap: 0.25rem;
  padding: 0.875rem;
  font-size: 0.8125rem;
}
.inspector__label {
  color: var(--cream-muted);
  font-size: 0.75rem;
}
.inspector__correlation-id {
  color: var(--lime);
  font-size: 0.875rem;
  overflow-wrap: anywhere;
}
</style>
