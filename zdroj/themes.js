// Tematické výbery: Vianoce, Oscary a filmové série v správnom poradí. Prenesené z Themes.swift.
import * as store from './store.js';
import { plural } from './rules.js';
import { LIST } from './themelist.js';

const GROUPS = { christmas: 'Vianoce', oscars: 'Oscary', series: 'Filmové série' };
const film = (id, name, year) => ({ id, tmdb: null, type: 'movie', name, original: null, year: +year, poster: `https://images.metahub.space/poster/medium/${id}/img`, wide: null, rating: null, genres: [], overview: null });

/** „@id|skupina|názov|poznámka“ a pod tým „IMDb ID|názov|rok“. */
export function parse(text) {
  const out = [];
  let head = null;
  for (const line of text.split('\n')) {
    const p = line.split('|');
    if (line.startsWith('@')) {
      head = p.length === 4 && Object.values(GROUPS).includes(p[1]) ? { id: p[0].slice(1), group: p[1], title: p[2], note: p[3] || null, isOrdered: p[1] === GROUPS.series, films: [] } : null;
      if (head) out.push(head);
    } else if (p.length === 3 && head) head.films.push(film(...p));
  }
  return out.filter(t => t.films.length);
}
export const ALL = parse(LIST);
export const byId = id => ALL.find(t => t.id === id);
export const fullTitle = t => t.note ? `${t.title} (${t.note})` : t.title;
/** „8 filmov · pozreté 3“ */
export function caption(t, watched = t.films.filter(f => store.isWatched(f.id)).length) {
  return [plural(t.films.length, 'film', 'filmy', 'filmov'), watched === t.films.length ? 'všetky pozreté' : watched ? `pozreté ${watched}` : null].filter(Boolean).join(' · ');
}
/** „Dr. No, Goldfinger, Thunderball a ďalšie“ */
export const names = t => t.films.slice(0, 6).map(f => f.name).join(', ') + (t.films.length > 6 ? ' a ďalšie' : '');

/** Od polovice novembra do Troch kráľov sú Vianoce prvé, inak posledné. */
export function sorted(now = new Date()) {
  const day = (now.getMonth() + 1) * 100 + now.getDate(), { christmas, oscars, series } = GROUPS;
  return (day >= 1115 || day <= 106 ? [christmas, oscars, series] : [series, oscars, christmas]).flatMap(g => ALL.filter(t => t.group === g));
}
/** Karty na Domov. Obrázok je pri sérii z prvého dielu, ktorý ešte nebol pozretý. */
export const cards = now => sorted(now).map(theme => ({ ...((theme.isOrdered ? theme.films.find(f => !store.isWatched(f.id)) : null) ?? theme.films[0]), name: theme.title, note: caption(theme), theme }));
