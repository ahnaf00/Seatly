<!-- A decorative, locally rendered concert poster drawn from the event's identity. -->
<script setup>
import { computed, useId } from 'vue'
import { posterArt } from '../../utils/posterArt.js'

const props = defineProps({ eventId: { type: Number, required: true } })
const art = computed(() => posterArt(props.eventId))
const id = useId()
const arch =
  'M-90 236 C-13 228 14 191 46 143 L107 55 C136 12 173 11 192 37 C218 73 184 125 166 159 C144 201 154 230 189 233 C245 238 281 157 316 106 C358 46 396 27 475 37'

// Adjacent facets share vertices so the folded fan has no gaps at any viewport size.
const fanCenter = { x: 252, y: 201 }
const bladeCount = 24
/** @param {number} step */
function fanEdge(step) {
  const angle = ((-176 + (step / (bladeCount * 2)) * 163) * Math.PI) / 180
  const radius = step % 2 === 0 ? 239 : 216
  return `${fanCenter.x + Math.cos(angle) * radius},${fanCenter.y + Math.sin(angle) * radius * 0.77}`
}

const blades = Array.from({ length: bladeCount * 2 }, (_, index) => {
  return `M${fanCenter.x} ${fanCenter.y} L${fanEdge(index)} L${fanEdge(index + 1)} Z`
})

const ribbonCount = 31
const ribbons = Array.from({ length: ribbonCount }, (_, i) => {
  const t = i / (ribbonCount - 1)
  const y = -16 + t * 237
  const twist = Math.cos(t * Math.PI * 2.15)
  const left = 176 - twist * 115
  const right = 256 + twist * 115
  return `M${left} ${y} C${left + 69} ${y - 27} ${right - 70} ${y + 18} ${right} ${y - 5}
          L${right - 6} ${y + 2} C${right - 76} ${y + 26} ${left + 61} ${y - 17} ${left} ${y + 5} Z`
})
</script>

<template>
  <svg
    class="event-poster"
    viewBox="0 0 420 224"
    preserveAspectRatio="xMidYMid slice"
    aria-hidden="true"
    focusable="false"
  >
    <defs>
      <radialGradient :id="`${id}-light`" cx="32%" cy="24%" r="94%">
        <stop :stop-color="art.glow" />
        <stop offset="1" :stop-color="art.paper" />
      </radialGradient>
      <pattern :id="`${id}-screen`" width="3.2" height="3.2" patternUnits="userSpaceOnUse">
        <circle cx=".7" cy=".7" r=".48" :fill="art.shadow" />
      </pattern>
      <filter :id="`${id}-grain`" x="0" y="0" width="100%" height="100%">
        <feTurbulence
          type="fractalNoise"
          baseFrequency=".82"
          numOctaves="2"
          :seed="art.grainSeed"
        />
        <feColorMatrix type="saturate" values="0" />
      </filter>
    </defs>
    <rect width="420" height="224" :fill="`url(#${id}-light)`" />
    <g :transform="`translate(${art.offset} 0) rotate(${art.angle} 210 112)`">
      <g v-if="art.motif === 'arches'" fill="none">
        <path
          v-for="stripe in 19"
          :key="stripe"
          :d="arch"
          :transform="`translate(${stripe * 3.45 - 33} ${stripe * 1.3})`"
          :stroke="stripe % 4 === 0 ? art.fold : art.ink"
          stroke-width="2.1"
        />
      </g>
      <g v-else-if="art.motif === 'fan'" transform="rotate(-14 217 128)">
        <path
          v-for="(blade, index) in blades"
          :key="index"
          :d="blade"
          :fill="index % 2 === 0 ? art.ink : art.fold"
          :stroke="art.shadow"
          stroke-width=".55"
        />
      </g>
      <g v-else transform="rotate(17 210 112)">
        <path
          v-for="(ribbon, index) in ribbons"
          :key="index"
          :d="ribbon"
          :fill="index % 6 === 0 ? art.fold : art.ink"
          :stroke="art.shadow"
          stroke-width=".6"
        />
      </g>
    </g>
    <rect width="420" height="224" :fill="`url(#${id}-screen)`" opacity=".22" />
    <rect width="420" height="224" :filter="`url(#${id}-grain)`" opacity=".12" />
  </svg>
</template>

<style scoped>
.event-poster {
  display: block;
  width: 100%;
  height: 100%;
  aspect-ratio: 420 / 224;
  overflow: hidden;
}
</style>
