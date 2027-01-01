// Od koľkých rokov film alebo seriál je, podľa údajov TMDB. Každá krajina to píše inak: „12“, „12A“, „FSK 16“, „PG-13“. Prenesené z AgeLimit.swift.

/** Prednosť má Slovensko a Česko, potom krajiny, ktoré vek uvádzajú číslom. Americké označenie je najmenej presné, preto je posledné. */
const COUNTRIES = ['SK', 'CZ', 'DE', 'AT', 'HU', 'NL', 'FR', 'GB', 'US'];
// „PG“ znamená len to, že majú rozhodnúť rodičia.
const US = { G: 0, 'TV-Y': 0, 'TV-G': 0, 'TV-Y7': 7, 'TV-Y7-FV': 7, 'PG-13': 13, 'TV-14': 14, R: 17, 'TV-MA': 17, 'NC-17': 18 };

/** 0 = pre všetkých, null = nedá sa povedať. */
export function years(certification, country) {
  const text = String(certification ?? '').trim().toUpperCase();
  if (!text) return null;
  if (country === 'US') return US[text] ?? null;
  const digits = text.match(/\d+/);
  if (digits) return +digits[0] <= 18 ? +digits[0] : null;
  return ['U', 'AL', 'TP', 'KN', 'T'].includes(text) ? 0 : null;
}
/** known = označenia podľa krajín; krajina ich môže mať viac, platí prvé, ktorému sa dá rozumieť. */
export function best(known) {
  for (const c of COUNTRIES) for (const text of known[c] ?? []) { const y = years(text, c); if (y != null) return y; }
  return null;
}
/** Označenia z odpovede TMDB: film má release_dates (najprv kino, typ 3), seriál content_ratings. */
export function certifications(d) {
  const out = {}, list = x => Array.isArray(x?.results) ? x.results.filter(c => c?.iso_3166_1) : [];
  for (const c of list(d.release_dates)) {
    const all = (Array.isArray(c.release_dates) ? c.release_dates : []).filter(Boolean);
    out[c.iso_3166_1] = [...all.filter(r => r.type === 3), ...all.filter(r => r.type !== 3)].map(r => r.certification);
  }
  for (const c of list(d.content_ratings)) (out[c.iso_3166_1] ??= []).push(c.rating);
  return out;
}
export const label = y => y === 0 ? 'pre všetkých' : `${y}+`;
export const spoken = y => y === 0 ? 'Pre všetkých' : `Od ${y} rokov`;
