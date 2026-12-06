<!-- Right-hand drawer used by the admin panel. A modal dialog: focus moves in on open, Tab stays
     inside, Escape or the backdrop closes it, and focus returns to the control that opened it. -->
<script setup>
import { nextTick, onBeforeUnmount, ref, useId, watch } from 'vue'
import { X } from '@lucide/vue'

const props = defineProps({
  open: { type: Boolean, required: true },
  title: { type: String, required: true },
  subtitle: { type: String, default: '' },
})
const emit = defineEmits({ close: () => true })
const titleId = useId()
/** @type {import('vue').Ref<HTMLElement | null>} */
const panel = ref(null)
/** @type {import('vue').Ref<HTMLButtonElement | null>} */
const closeButton = ref(null)
/** @type {Element | null} */
let returnFocus = null

const FOCUSABLE =
  'a[href], button:not([disabled]), input:not([disabled]), select:not([disabled]), textarea:not([disabled]), [tabindex]:not([tabindex="-1"])'

watch(
  () => props.open,
  async (open) => {
    if (open) {
      returnFocus = document.activeElement
      document.body.style.overflow = 'hidden'
      await nextTick()
      closeButton.value?.focus()
    } else {
      document.body.style.overflow = ''
      if (returnFocus instanceof HTMLElement) returnFocus.focus()
      returnFocus = null
    }
  },
)
onBeforeUnmount(() => {
  document.body.style.overflow = ''
})

/** @param {KeyboardEvent} event */
function onKeydown(event) {
  if (event.key === 'Escape') {
    event.stopPropagation()
    emit('close')
    return
  }
  if (event.key !== 'Tab' || !panel.value) return
  const items = Array.from(panel.value.querySelectorAll(FOCUSABLE)).filter(
    (node) => node instanceof HTMLElement && node.offsetParent !== null,
  )
  const first = items[0]
  const last = items[items.length - 1]
  if (!(first instanceof HTMLElement) || !(last instanceof HTMLElement)) return
  if (event.shiftKey && document.activeElement === first) {
    event.preventDefault()
    last.focus()
  } else if (!event.shiftKey && document.activeElement === last) {
    event.preventDefault()
    first.focus()
  }
}
</script>

<template>
  <Teleport to="body">
    <Transition name="slide-over">
      <div v-if="open" class="slide-over" @click.self="emit('close')" @keydown="onKeydown">
        <div
          ref="panel"
          class="slide-over__panel"
          role="dialog"
          aria-modal="true"
          :aria-labelledby="titleId"
        >
          <header class="slide-over__head">
            <div>
              <h2 :id="titleId">{{ title }}</h2>
              <p v-if="subtitle" class="muted slide-over__subtitle">{{ subtitle }}</p>
            </div>
            <button
              ref="closeButton"
              type="button"
              class="btn btn--secondary btn--sm"
              @click="emit('close')"
            >
              <X :size="14" aria-hidden="true" /> Close
            </button>
          </header>
          <div class="slide-over__body"><slot /></div>
        </div>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.slide-over {
  position: fixed;
  z-index: 60;
  inset: 0;
  display: flex;
  justify-content: flex-end;
  background: rgb(17 17 17 / 0.72);
}
.slide-over__panel {
  --focus: var(--lime);
  display: flex;
  flex-direction: column;
  width: min(100vw, 33.75rem);
  height: 100%;
  background: #111111;
  color: var(--cream);
  box-shadow: var(--chamfer-strong);
}
.slide-over__head {
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  gap: 0.75rem;
  padding: 1.125rem 1.25rem;
  border-bottom: 1px solid var(--line);
}
.slide-over__head h2 {
  color: var(--cream);
  font-size: 1.125rem;
}
.slide-over__subtitle {
  margin-top: 0.125rem;
  font-size: 0.8125rem;
  overflow-wrap: anywhere;
}
.slide-over__body {
  display: grid;
  flex: 1;
  align-content: start;
  gap: 1rem;
  padding: 1.25rem;
  overflow-y: auto;
}
.slide-over-enter-active,
.slide-over-leave-active {
  transition: opacity var(--motion);
}
.slide-over-enter-active .slide-over__panel,
.slide-over-leave-active .slide-over__panel {
  transition: transform var(--motion) ease;
}
.slide-over-enter-from,
.slide-over-leave-to {
  opacity: 0;
}
.slide-over-enter-from .slide-over__panel,
.slide-over-leave-to .slide-over__panel {
  transform: translateX(1.5rem);
}
</style>
