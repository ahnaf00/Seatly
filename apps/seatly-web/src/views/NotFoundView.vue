<!-- Friendly fallback for any unknown address. -->
<script setup>
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
</script>

<template>
  <section class="band band--alt band--fill">
    <div class="container band__inner not-found">
      <BaseEmptyState
        :heading-level="1"
        tag="Error 404"
        tone="signal"
        title="Page not found"
        message="The address may be mistyped, or the page no longer exists."
      >
        <RouterLink to="/" class="btn">Back to events</RouterLink>
        <RouterLink to="/my-tickets" class="btn btn--secondary">My Tickets</RouterLink>
      </BaseEmptyState>
    </div>
  </section>
</template>

<style scoped>
.not-found {
  display: grid;
  justify-items: center;
  padding-block: clamp(2rem, 6vw, 4rem);
}
</style>
