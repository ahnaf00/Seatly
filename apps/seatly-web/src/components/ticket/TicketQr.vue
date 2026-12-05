<!-- Display the issued QR in an isolated image context on a white scanning surface. -->
<script setup>
defineProps({
  url: { type: String, required: true },
  reference: { type: String, required: true },
})
</script>

<template>
  <div class="ticket-qr">
    <img :src="url" :alt="`Ticket QR code for ${reference}`" width="144" height="144" />
  </div>
</template>

<style scoped>
.ticket-qr {
  display: grid;
  place-items: center;
  padding: 0.5rem;
  background: white;
  border: 1px solid #d7d2c4;
  border-radius: 0.35rem;
  width: fit-content;
}
.ticket-qr img {
  display: block;
  width: clamp(5.25rem, 14vw, 8.5rem);
  height: auto;
  image-rendering: pixelated;
}
</style>
