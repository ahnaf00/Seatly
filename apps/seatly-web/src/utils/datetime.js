// Format API instants for display in the visitor's own locale and time zone.
// Dates always come from the server's ISO string; never derive one with toISOString().

/**
 * @param {string} iso ISO-8601 instant from the API.
 * @param {string} [locale] Defaults to the browser locale.
 * @param {string} [timeZone] Defaults to the browser time zone.
 * @returns {string} For example "Fri, 8 Jan 2027, 7:00 pm GMT+8".
 */
export function datetime(iso, locale, timeZone) {
  return new Intl.DateTimeFormat(locale, {
    weekday: 'short',
    day: 'numeric',
    month: 'short',
    year: 'numeric',
    hour: 'numeric',
    minute: '2-digit',
    timeZoneName: 'short',
    timeZone,
  }).format(new Date(iso))
}
