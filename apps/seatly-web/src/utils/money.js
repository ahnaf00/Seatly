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
