<!-- Create-event form (FR-ADM-03): at an existing venue, reusing its seats, or at a new venue built
     from sections. Client checks mirror the API's rules; the API's own 422 message is shown too. -->
<script setup>
import { computed, reactive, ref } from 'vue'
import { Plus, X } from '@lucide/vue'
import { createEvent, listVenues } from '@/api/admin.api.js'
import { describeError } from '@/api/errors.js'
import { useAdminRequest } from '@/composables/useAdminRequest.js'
import { useAdminSessionStore } from '@/stores/adminSession.store.js'
import { toMinorUnits } from '@/utils/money.js'

/** @import { AdminEvent, NewEvent } from '@/types/admin.js' */

const MAX_SECTIONS = 10
const MAX_SEATS = 500
const MAX_PRICE_MINOR = 100_000_000

const emit = defineEmits({
  created: (/** @type {AdminEvent} */ event) => typeof event.id === 'number',
  cancel: () => true,
})
const session = useAdminSessionStore()
const venues = useAdminRequest((token, signal) => listVenues(token, signal))

const form = reactive({
  title: '',
  startsAt: '',
  price: '',
  currency: 'SGD',
  status: /** @type {'DRAFT' | 'ON_SALE'} */ ('DRAFT'),
  venueMode: /** @type {'existing' | 'new'} */ ('existing'),
  venueId: '',
  venueName: '',
  venueCity: '',
})
const sections = ref([{ label: 'A', rows: 5, seatsPerRow: 10 }])
/** @type {import('vue').Ref<Record<string, string>>} */
const errors = ref({})
/** @type {import('vue').Ref<string | null>} */
const serverError = ref(null)
const submitting = ref(false)

const totalSeats = computed(() =>
  sections.value.reduce(
    (sum, section) => sum + (Number(section.rows) || 0) * (Number(section.seatsPerRow) || 0),
    0,
  ),
)

function addSection() {
  if (sections.value.length >= MAX_SECTIONS) return
  const used = new Set(sections.value.map((section) => section.label.toUpperCase()))
  const label = [...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'].find((letter) => !used.has(letter)) ?? ''
  sections.value.push({ label, rows: 4, seatsPerRow: 10 })
}

/** @param {number} index */
function removeSection(index) {
  if (sections.value.length > 1) sections.value.splice(index, 1)
}

/** @returns {NewEvent | null} The request body, or null after recording field errors. */
function validate() {
  /** @type {Record<string, string>} */
  const found = {}
  const title = form.title.trim()
  if (!title) found.title = 'Enter a title.'
  else if (title.length > 120) found.title = 'Use 120 characters or fewer.'

  const starts = form.startsAt ? new Date(form.startsAt) : null
  if (!starts || Number.isNaN(starts.getTime())) found.startsAt = 'Choose a start date and time.'
  else if (starts.getTime() <= Date.now()) found.startsAt = 'The start must be in the future.'

  const currency = form.currency.trim().toUpperCase()
  if (!/^[A-Z]{3}$/.test(currency)) found.currency = 'Use a three-letter code, such as SGD.'
  const priceMinor = toMinorUnits(form.price, currency)
  if (priceMinor === null || priceMinor > MAX_PRICE_MINOR)
    found.price = 'Enter a price such as 24.00.'

  if (form.venueMode === 'existing') {
    if (!form.venueId) found.venue = 'Choose a venue.'
  } else {
    if (!form.venueName.trim()) found.venueName = 'Enter the venue name.'
    if (!form.venueCity.trim()) found.venueCity = 'Enter the city.'
    const labels = sections.value.map((section) => section.label.trim().toUpperCase())
    const badSection = sections.value.some(
      (section) =>
        !section.label.trim() ||
        section.label.trim().length > 8 ||
        !Number.isInteger(Number(section.rows)) ||
        Number(section.rows) < 1 ||
        Number(section.rows) > 50 ||
        !Number.isInteger(Number(section.seatsPerRow)) ||
        Number(section.seatsPerRow) < 1 ||
        Number(section.seatsPerRow) > 100,
    )
    if (badSection)
      found.sections =
        'Each section needs a label (up to 8 characters), 1–50 rows and 1–100 seats per row.'
    else if (new Set(labels).size !== labels.length)
      found.sections = 'Section labels must be unique.'
    else if (totalSeats.value > MAX_SEATS)
      found.sections = `A new venue can have at most ${MAX_SEATS} seats (${totalSeats.value} configured).`
  }

  errors.value = found
  if (Object.keys(found).length > 0 || !starts || priceMinor === null) return null

  /** @type {NewEvent} */
  const body = {
    title,
    starts_at: starts.toISOString(),
    price_minor: priceMinor,
    currency,
    status: form.status,
  }
  if (form.venueMode === 'existing') body.venue_id = Number(form.venueId)
  else
    body.venue = {
      name: form.venueName.trim(),
      city: form.venueCity.trim(),
      sections: sections.value.map((section) => ({
        label: section.label.trim().toUpperCase(),
        rows: Number(section.rows),
        seats_per_row: Number(section.seatsPerRow),
      })),
    }
  return body
}

async function submit() {
  serverError.value = null
  const body = validate()
  const token = session.token
  if (!body || !token || submitting.value) return
  submitting.value = true
  try {
    emit('created', await createEvent(body, token))
  } catch (caught) {
    if (!session.handle(caught)) serverError.value = describeError(caught)
  } finally {
    submitting.value = false
  }
}
</script>

<template>
  <form class="create-event" novalidate @submit.prevent="submit">
    <div class="field">
      <div class="field__label"><label for="ce-title">Event title</label></div>
      <input
        id="ce-title"
        v-model="form.title"
        class="input"
        maxlength="120"
        placeholder="Harbour Strings"
        :aria-invalid="errors.title ? 'true' : 'false'"
        :aria-describedby="errors.title ? 'ce-title-error' : undefined"
      />
      <p v-if="errors.title" id="ce-title-error" class="field-error">{{ errors.title }}</p>
    </div>

    <div class="field">
      <div class="field__label">
        <label for="ce-starts">Starts</label><span class="field__hint">Your local time</span>
      </div>
      <input
        id="ce-starts"
        v-model="form.startsAt"
        class="input"
        type="datetime-local"
        :aria-invalid="errors.startsAt ? 'true' : 'false'"
        :aria-describedby="errors.startsAt ? 'ce-starts-error' : undefined"
      />
      <p v-if="errors.startsAt" id="ce-starts-error" class="field-error">{{ errors.startsAt }}</p>
    </div>

    <div class="create-event__pair">
      <div class="field">
        <div class="field__label"><label for="ce-price">Price</label></div>
        <input
          id="ce-price"
          v-model="form.price"
          class="input mono"
          inputmode="decimal"
          placeholder="28.00"
          :aria-invalid="errors.price ? 'true' : 'false'"
          :aria-describedby="errors.price ? 'ce-price-error' : undefined"
        />
        <p v-if="errors.price" id="ce-price-error" class="field-error">{{ errors.price }}</p>
      </div>
      <div class="field">
        <div class="field__label"><label for="ce-currency">Currency</label></div>
        <input
          id="ce-currency"
          v-model="form.currency"
          class="input mono"
          maxlength="3"
          autocapitalize="characters"
          :aria-invalid="errors.currency ? 'true' : 'false'"
          :aria-describedby="errors.currency ? 'ce-currency-error' : undefined"
        />
        <p v-if="errors.currency" id="ce-currency-error" class="field-error">
          {{ errors.currency }}
        </p>
      </div>
    </div>

    <div class="field">
      <div class="field__label"><label for="ce-status">Status</label></div>
      <select id="ce-status" v-model="form.status" class="input">
        <option value="DRAFT">Draft (admin only)</option>
        <option value="ON_SALE">On sale</option>
      </select>
    </div>

    <fieldset class="create-event__venue">
      <legend class="field__label">Venue</legend>
      <div class="pill-row" role="group" aria-label="Venue type">
        <button
          type="button"
          class="pill"
          :aria-pressed="form.venueMode === 'existing'"
          @click="form.venueMode = 'existing'"
        >
          Existing venue
        </button>
        <button
          type="button"
          class="pill"
          :aria-pressed="form.venueMode === 'new'"
          @click="form.venueMode = 'new'"
        >
          New venue
        </button>
      </div>

      <div v-if="form.venueMode === 'existing'" class="field">
        <div class="field__label"><label for="ce-venue">Choose a venue</label></div>
        <select
          id="ce-venue"
          v-model="form.venueId"
          class="input"
          :disabled="!venues.data.value"
          :aria-invalid="errors.venue ? 'true' : 'false'"
          :aria-describedby="errors.venue ? 'ce-venue-error' : undefined"
        >
          <option value="" disabled>{{ venues.data.value ? 'Select…' : 'Loading venues…' }}</option>
          <option
            v-for="venue in venues.data.value ?? []"
            :key="venue.id"
            :value="String(venue.id)"
          >
            {{ venue.name }} · {{ venue.city }} ({{ venue.seat_count }} seats)
          </option>
        </select>
        <p v-if="errors.venue" id="ce-venue-error" class="field-error">{{ errors.venue }}</p>
        <p v-else-if="venues.error.value" class="field-error">{{ venues.error.value }}</p>
      </div>

      <div
        v-else
        class="plate-well create-event__builder"
        :class="{ 'cut-signal': totalSeats > MAX_SEATS }"
      >
        <div class="create-event__pair">
          <div class="field">
            <div class="field__label"><label for="ce-vname">Venue name</label></div>
            <input
              id="ce-vname"
              v-model="form.venueName"
              class="input"
              maxlength="120"
              :aria-invalid="errors.venueName ? 'true' : 'false'"
            />
            <p v-if="errors.venueName" class="field-error">{{ errors.venueName }}</p>
          </div>
          <div class="field">
            <div class="field__label"><label for="ce-vcity">City</label></div>
            <input
              id="ce-vcity"
              v-model="form.venueCity"
              class="input"
              maxlength="120"
              :aria-invalid="errors.venueCity ? 'true' : 'false'"
            />
            <p v-if="errors.venueCity" class="field-error">{{ errors.venueCity }}</p>
          </div>
        </div>

        <div class="create-event__sections-head">
          <span class="field__label">Sections</span>
          <span
            class="tag"
            :class="totalSeats > MAX_SEATS ? 'tag--signal' : 'tag--lime'"
            role="status"
            >{{ totalSeats }} / {{ MAX_SEATS }} seats</span
          >
        </div>
        <div v-for="(section, index) in sections" :key="index" class="create-event__section">
          <div class="field">
            <label class="field__label" :for="`ce-s${index}-label`">Label</label>
            <input
              :id="`ce-s${index}-label`"
              v-model="section.label"
              class="input mono"
              maxlength="8"
            />
          </div>
          <div class="field">
            <label class="field__label" :for="`ce-s${index}-rows`">Rows</label>
            <input
              :id="`ce-s${index}-rows`"
              v-model.number="section.rows"
              class="input mono"
              type="number"
              min="1"
              max="50"
            />
          </div>
          <div class="field">
            <label class="field__label" :for="`ce-s${index}-seats`">Seats per row</label>
            <input
              :id="`ce-s${index}-seats`"
              v-model.number="section.seatsPerRow"
              class="input mono"
              type="number"
              min="1"
              max="100"
            />
          </div>
          <button
            type="button"
            class="btn btn--secondary btn--sm create-event__remove"
            :disabled="sections.length <= 1"
            :aria-label="`Remove section ${section.label || index + 1}`"
            @click="removeSection(index)"
          >
            <X :size="14" aria-hidden="true" />
          </button>
        </div>
        <p v-if="errors.sections" class="field-error" role="alert">{{ errors.sections }}</p>
        <button
          type="button"
          class="btn btn--secondary btn--sm create-event__add"
          :disabled="sections.length >= MAX_SECTIONS"
          @click="addSection"
        >
          <Plus :size="14" aria-hidden="true" /> Add section
        </button>
      </div>
    </fieldset>

    <p v-if="serverError" class="notice" role="alert">{{ serverError }}</p>

    <div class="create-event__actions">
      <button type="submit" class="btn btn--block" :disabled="submitting">
        <span v-if="submitting" class="spinner" aria-hidden="true"></span>
        {{ submitting ? 'Creating…' : 'Create event' }}
      </button>
      <button type="button" class="btn btn--secondary btn--block" @click="emit('cancel')">
        Cancel
      </button>
    </div>
  </form>
</template>

<style scoped>
.create-event {
  display: grid;
  gap: 0.875rem;
}
.create-event__pair {
  display: grid;
  grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
  gap: 0.625rem;
}
.create-event__venue {
  display: grid;
  gap: 0.75rem;
  margin: 0;
  padding: 0;
  border: 0;
  min-width: 0;
}
.create-event__builder {
  display: grid;
  gap: 0.75rem;
  padding: 0.875rem;
}
.create-event__sections-head {
  display: flex;
  justify-content: space-between;
  align-items: center;
}
.create-event__section {
  display: grid;
  grid-template-columns: 4.5rem minmax(0, 1fr) minmax(0, 1fr) auto;
  gap: 0.375rem;
  align-items: end;
}
.create-event__remove {
  min-height: 2.75rem;
}
.create-event__add {
  justify-self: start;
}
.create-event__actions {
  display: grid;
  gap: 0.5rem;
  padding-top: 0.5rem;
  border-top: 1px solid var(--line);
}
</style>
