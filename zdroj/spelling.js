// Hľadanie s preklepmi: keď TMDB na text nič poriadne nenájde, vyberú sa názvy, ktoré sa naň podobajú. Prenesené zo Spelling.swift.
import * as store from './store.js';
import * as tmdb from './tmdb.js';
import { fold, tokens } from './rules.js';

/** Od tejto podobnosti ide o ten istý názov s preklepom. */
const SIMILAR = 0.7;
export const words = s => tokens(fold(s).toLowerCase());

/** Každé hľadané slovo je v niektorom z názvov, posledné môže byť ešte nedopísané. */
export function fits(query, names) {
  const wanted = words(query);
  return wanted.length > 0 && names.some(n => { const w = words(n); return wanted.every(q => w.some(x => x.startsWith(q))); });
}

/** Koľko preklepov delí hľadaný text od začiatku názvu. Prehodené susedné písmená sú jeden. */
export function distance(a, b) {
  let before = [], last = [...Array(b.length + 1).keys()];
  for (let i = 0; i < a.length; i++) {
    const row = [i + 1];
    for (let j = 0; j < b.length; j++) {
      let d = Math.min(last[j + 1] + 1, row[j] + 1, last[j] + (a[i] === b[j] ? 0 : 1));
      if (i && j && a[i] === b[j - 1] && a[i - 1] === b[j]) d = Math.min(d, before[j - 1] + 1);
      row.push(d);
    }
    before = last;
    last = row;
  }
  return Math.min(...last);
}

/** 1 = rovnaké, 0 = nič spoločné. Medzery nerozhodujú („samdoma“) a názov môže pokračovať ďalej. */
export function likeness(query, names) {
  const q = [...words(query).join('')];
  let best = 0;
  if (q.length < 3) return 0;
  for (const n of names) {
    const w = words(n);
    // Hľadať sa dá aj podľa slova uprostred názvu.
    w.forEach((_, start) => {
      const text = [...w.slice(start).join('')].slice(0, q.length + 4);
      // Krátky názov v dlhom hľadaní nie je zhoda: „Duna“ nie je „Dunajská kráľovná“.
      if (text.length * 2 >= q.length) best = Math.max(best, 1 - distance(q, text) / q.length);
    });
  }
  return best;
}
/** Začiatky slov; preklep býva skôr na konci a TMDB podľa nich názov nájde. */
export const shortened = query => words(query).map(w => { const c = [...w]; return c.slice(0, Math.max(3, Math.floor(c.length * 3 / 5))).join(''); }).join(' ');

export const namesOf = t => [t.title, t.name, t.original_title, t.original_name].filter(Boolean);
/** Nenašlo sa, čo je napísané, alebo je to len neznámy film s názvom podobným preklepu. */
export const isNeeded = (query, found) => [...words(query).join('')].length >= 4 && !found.some(t => (t.vote_count ?? 0) >= 50 && fits(query, namesOf(t)));

/** Podobné prvé, za nimi zvyšok toho, čo sa našlo. extra = [{ item, hint }], kde hint je názov, pod ktorým titul našla Cinemeta. */
export function rank(query, found, extra) {
  const key = t => `${t.media_type ?? ''} ${t.id}`, seen = new Set(), scored = [];
  for (const { item, hint } of [...found.map(item => ({ item })), ...extra]) {
    if (seen.has(key(item))) continue;
    seen.add(key(item));
    const like = likeness(query, [...namesOf(item), hint].filter(Boolean));
    // Z podobných skôr ten, ktorý pozná viac ľudí.
    if (like >= SIMILAR) scored.push({ item, score: like + 0.2 * Math.min(1, Math.log10((item.vote_count ?? 0) + 1) / 4) });
  }
  if (!scored.length) return null;
  const best = scored.sort((a, b) => b.score - a.score).map(s => s.item), shown = new Set(best.map(key));
  return [...best, ...found.filter(t => !shown.has(key(t)))];
}

/** metas = výsledky z addonov; Cinemeta preklepy v názvoch zvláda. Vráti null, keď sa nič podobné nenašlo. */
export async function repair(query, found, metas) {
  if (!store.tmdbKey()) return null;
  const pick = type => [...new Map(metas.filter(m => m.type === type && m.id.startsWith('tt')).map(m => [m.id, m])).values()].slice(0, 6);
  const extra = (await Promise.all([...pick('movie'), ...pick('series')].map(async m => ({ item: await tmdb.findItem(m.id), hint: m.name })))).filter(x => x.item?.poster_path);
  const r = rank(query, found, extra);
  if (r) return r;
  const short = shortened(query);
  if (short === query.toLowerCase()) return null;
  const wider = await tmdb.search(short).catch(() => null);
  return rank(query, found, [...extra, ...(wider?.titles ?? []).map(item => ({ item }))]);
}
