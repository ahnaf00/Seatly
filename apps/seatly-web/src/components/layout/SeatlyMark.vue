<!-- The Seatly ticket glyph: a notched stub with a perforation line, etched in lime. -->
<script setup>
defineProps({ size: { type: Number, default: 22 } })
</script>

<template>
  <svg
    class="seatly-mark"
    :width="size"
    :height="size"
    viewBox="0 0 24 24"
    fill="none"
    aria-hidden="true"
    focusable="false"
  >
    <path
      d="M3 6h18v4a2 2 0 0 0 0 4v4H3v-4a2 2 0 0 0 0-4V6Z"
      stroke="currentColor"
      stroke-width="1.8"
      stroke-linejoin="miter"
    />
    <path d="M10 6v12" stroke="currentColor" stroke-width="1.5" stroke-dasharray="2.5 2.5" />
  </svg>
</template>

<style scoped>
.seatly-mark {
  flex: none;
  color: var(--lime);
}
</style>
