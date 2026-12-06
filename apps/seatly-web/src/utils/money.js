// Format integer minor units (cents) as localised currency without floating-point drift.

/**
 * @param {number} amountMinor Amount in the currency's smallest unit, e.g. 2400 for SGD 24.00.
 * @param {string} currency ISO 4217 code.
 * @param {string} [locale] Defaults to the browser locale.
 * @returns {string} For example "SGD 24.00" or "S$24.00", depending on locale.
 */
export function money(amountMinor, currency, locale) {
  const format = new Intl.NumberFormat(locale, { style: 'currency', currency })
  const digits = format.resolvedOptions().maximumFractionDigits ?? 2
  return format.format(amountMinor / 10 ** digits)
}

/**
 * Number of minor-unit digits for a currency (2 for SGD, 0 for JPY).
 * @param {string} currency ISO 4217 code.
 * @returns {number | null} Digits, or null for an unknown code.
 */
export function minorDigits(currency) {
  try {
    const format = new Intl.NumberFormat('en', { style: 'currency', currency })
    return format.resolvedOptions().maximumFractionDigits ?? 2
  } catch {
    return null
  }
}

/**
 * Convert a typed amount such as "24.5" into integer minor units (2450) without floating point.
 * @param {string} text Amount as typed, with a dot as the decimal separator.
 * @param {string} currency ISO 4217 code.
 * @returns {number | null} Minor units, or null when the text or currency is not valid.
 */
export function toMinorUnits(text, currency) {
  const digits = minorDigits(currency)
  const match = /^(\d{1,9})(?:\.(\d+))?$/.exec(text.trim())
  if (digits === null || !match) return null
  const [, whole = '0', fraction = ''] = match
  if (fraction.length > digits) return null
  return Number(whole) * 10 ** digits + Number(fraction.padEnd(digits, '0') || '0')
}
