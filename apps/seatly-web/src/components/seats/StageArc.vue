<!-- Mark the stage end of the auditorium with the curve of a proscenium. -->
<template>
  <div class="stage-arc">
    <svg viewBox="0 0 400 35" preserveAspectRatio="none" aria-hidden="true">
      <path d="M 3 33 Q 200 -14 397 33" fill="none" stroke="currentColor" stroke-width="2" />
    </svg>
    <span>Stage</span>
  </div>
</template>

<style scoped>
.stage-arc {
  width: min(70%, 26rem);
  position: relative;
  margin: 0.25rem auto 0;
  text-align: center;
  padding-top: 1.65rem;
}
.stage-arc svg {
  position: absolute;
  inset: 0;
  width: 100%;
  height: 2.15rem;
  color: var(--color-accent);
}
.stage-arc span {
  color: var(--color-muted);
  font-size: 0.75rem;
  font-weight: 700;
  letter-spacing: 0.2em;
  text-transform: uppercase;
}
</style>
