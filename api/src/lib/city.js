// City name normalization for matching. Cities are free text entered by users
// (no hardcoded governorate list); normalization makes "الرياض" match "رياض"
// and tolerates diacritics and alef variants.
export function normalizeCity(input) {
  return String(input || '')
    .trim()
    .replace(/[ً-ْٰ]/g, '')
    .replace(/[أإآ]/g, 'ا')
    .replace(/ى/g, 'ي')
    .replace(/\s+/g, ' ')
    .replace(/^ال/, '')
    .toLowerCase();
}

export function isValidCity(input) {
  const city = String(input || '').trim();
  return city.length >= 2 && city.length <= 60;
}
