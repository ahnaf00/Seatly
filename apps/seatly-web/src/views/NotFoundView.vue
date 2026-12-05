<!-- Friendly fallback for any unknown address. -->
<script setup>
import BaseEmptyState from '@/components/base/BaseEmptyState.vue'
</script>

<template>
  <div class="container not-found">
    <BaseEmptyState
      :heading-level="1"
      title="This page has left the stage"
      message="The address may be mistyped, or the page no longer exists."
    >
      <RouterLink to="/" class="button">Back to events</RouterLink>
    </BaseEmptyState>
  </div>
</template>

<style scoped>
.not-found {
  padding-block: clamp(2.5rem, 7vw, 6rem);
}
</style>
