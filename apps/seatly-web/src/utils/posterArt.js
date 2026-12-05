// Select the inks, composition, and print variation for an event's abstract poster.
/** @typedef {{ motif: string, paper: string, glow: string, ink: string, fold: string, shadow: string }} Edition */
/** @type {readonly [Edition, Edition, Edition]} */
const editions = [
  {
    motif: 'arches',
    paper: '#bc4c24',
    glow: '#f18a43',
    ink: '#ffcf73',
    fold: '#ed994a',
    shadow: '#773318',
  },
  {
    motif: 'fan',
    paper: '#244b43',
    glow: '#568174',
    ink: '#e7e9ae',
    fold: '#8fb29a',
    shadow: '#153b34',
  },
  {
    motif: 'ribbons',
    paper: '#553652',
    glow: '#946386',
    ink: '#e8bce4',
    fold: '#ad78a5',
    shadow: '#39293e',
  },
]

/**
 * Map an event ID to its reproducible poster edition.
 * @param {number} eventId Numeric catalogue ID.
 * @returns {Edition & { angle: number, offset: number, grainSeed: number }} Print palette and layout parameters.
 */
export function posterArt(eventId) {
  const index = Number.isSafeInteger(eventId) ? Math.abs(eventId - 1) : 0
  const edition = editions[index % editions.length] ?? editions[0]
  const variation = Math.floor(index / editions.length)

  return {
    ...edition,
    angle: ((variation * 7) % 19) - 4,
    offset: ((variation * 13) % 37) - 6,
    grainSeed: (index % 101) + 1,
  }
}
