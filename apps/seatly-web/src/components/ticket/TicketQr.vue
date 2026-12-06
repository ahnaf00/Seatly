<!-- Display the issued QR in an isolated image context on a light scanning surface. -->
<script setup>
defineProps({
  url: { type: String, required: true },
  reference: { type: String, required: true },
})
</script>

<template>
  <div class="ticket-qr">
    <img :src="url" :alt="`Ticket QR code for ${reference}`" width="148" height="148" />
  </div>
</template>

<style scoped>
/* Scanners need a dark code on a light field, so the QR keeps its own cream well. */
.ticket-qr {
  display: grid;
  place-items: center;
  padding: 0.625rem;
  border-radius: var(--radius);
  background: #ffffff;
  box-shadow: var(--chamfer-lime);
  width: fit-content;
}
.ticket-qr img {
  display: block;
  width: clamp(7rem, 30vw, 9.25rem);
  height: auto;
  image-rendering: pixelated;
}
</style>
