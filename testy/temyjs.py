# Témy sa do webu prepisujú z Topics.swift, aby boli v oboch appkách rovnaké.
import re, json
src = open('/home/user/kino-app/Kino/Topics.swift').read()
def js(s): return "'" + s.replace("\\", "\\\\").replace("'", "\\'") + "'"
out = []
for m in re.finditer(r'FilmTopic\(id: "([^"]+)", title: "([^"]+)", text: "([^"]+)",\s*cover: "(tt\d+)", keywords: \[([^\]]+)\](?:, genres: \[([^\]]+)\])?(?:, without: (\d+))?\)', src):
    i, t, x, c, k, g, w = m.groups()
    out.append(f"  {{ id: {js(i)}, title: {js(t)}, text: {js(x)}, cover: '{c}', keywords: [{k}]" + (f", genres: [{g}]" if g else '') + (f", without: {w}" if w else '') + " },")
assert len(out) == 24
open('zdroj/topics.js', 'w').write("""// Filmy podľa témy a slovenské a české filmy. Vyberá ich TMDB, preto sa zoznamy samy dopĺňajú. Prenesené z Topics.swift.

/** Slovenské a české filmy, na Domove majú vlastný riadok. Dokumenty sú vynechané, medzi novinkami by ich bola väčšina. */
export const LOCAL = { id: 'sk-cz', title: 'Slovenské a české filmy', text: 'Filmy nakrútené po slovensky alebo po česky.', without: 99, languages: ['sk', 'cs'] };

/** cover = film, ktorého obrázok je na karte; keywords = kľúčové slová TMDB, stačí jedno z nich; genres = aspoň jeden z nich film mať musí. */
export const ALL = [
""" + "\n".join(out) + """
];
export const byId = id => id === LOCAL.id ? LOCAL : ALL.find(t => t.id === id);

/** Čo sa pridá k otázke na TMDB. */
export function query(t, sort) {
  const q = {};
  if (t.keywords) q.with_keywords = t.keywords.join('|');
  if (t.genres) q.with_genres = t.genres.join('|');
  if (t.without) q.without_genres = t.without;
  if (!t.languages) {
    // Film, ktorý skoro nikto nehodnotil, často ešte ani nevyšiel.
    q['vote_count.gte'] = { popular: 50, rating: 300, newest: 20 }[sort];
  } else {
    q.with_original_language = t.languages.join('|');
    // Hodnotí ich málo ľudí. Krátke a študentské filmy sa vynechajú podľa dĺžky.
    q['with_runtime.gte'] = 60;
    q['vote_count.gte'] = { popular: 3, rating: 30, newest: 1 }[sort];
  }
  return q;
}
/** Karty na Domov. */
export const CARDS = ALL.map(topic => ({ id: topic.cover, tmdb: null, type: 'movie', name: topic.title, original: null, year: null, poster: null, wide: null, rating: null, genres: [], overview: null, topic }));
""")
