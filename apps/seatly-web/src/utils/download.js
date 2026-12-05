// Keep server-supplied SVG outside the document's executable markup.
/**
 * Build an image/download URL scoped to the caller's component lifetime.
 * @param {string} svg Issued QR image from the booking API.
 * @returns {string} Object URL; revoke it when the ticket changes or unmounts.
 */
export function svgObjectUrl(svg) {
  return URL.createObjectURL(new Blob([svg], { type: 'image/svg+xml' }))
}
