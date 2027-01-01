// TMDB: údaje o tituloch, objavovanie, hľadanie, podobné filmy a herci.
// Prenesené z TMDB.swift, LocalTitles.swift, TitleFacts.swift, TitleLinks.swift, Similar.swift, People.swift a Genres.swift.
import * as store from './store.js';
import { getJSON, HTTPError, plain, parseName, episodeIn, namesOf, meta as addonMeta } from './addons.js';
import { fold, tokens, plural } from './rules.js';
import { minutesTo, SHORTEST } from './care.js';
import * as age from './age.js';
import * as topics from './topics.js';
import { titleName, knownTitle, seriesParts, TitleMatcher } from './match.js';

export const image = (path, size) => path ? (path.startsWith('/') ? `https://image.tmdb.org/t/p/${size}${path}` : path) : null;
export const today = () => { const d = new Date(); return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`; };

// MARK: Otázky (najviac osem naraz, odpoveď sa pol hodiny pamätá)

const answers = new Map();
let running = 0;
const waiting = [];
async function slot() { if (running >= 8) await new Promise(r => waiting.push(r)); running++; }
function release() { running--; waiting.shift()?.(); }

export function get(path, query = {}) {
  const key = store.tmdbKey();
  if (!key) return Promise.reject(new HTTPError(401));
  const q = new URLSearchParams(Object.entries(query).filter(([, v]) => v != null)), id = path + '?' + q;
  const hit = answers.get(id);
  if (hit && Date.now() - hit.t < 30 * 60_000) return hit.p;
  // Dlhý reťazec (JWT) je „API Read Access Token“, krátky je klasický kľúč.
  const bearer = key.length > 60;
  if (!bearer) q.set('api_key', key);
  const p = (async () => {
    await slot();
    try { return await getJSON(`https://api.themoviedb.org/3/${path}?${q}`, bearer ? { headers: { Authorization: 'Bearer ' + key } } : {}); }
    finally { release(); }
  })();
  if (answers.size > 250) answers.delete(answers.keys().next().value);
  answers.set(id, { t: Date.now(), p });
  p.catch(() => answers.delete(id));
  return p;
}
store.onChange(what => { if (what === 'tmdb' || what === 'all') answers.clear(); });

const results = r => (r?.results ?? []).filter(i => i?.id);
const SK = { language: 'sk-SK', include_adult: 'false' };

// MARK: Titul na obrazovke

/** Pár hlasov ešte nič nehovorí. */
const ratingOf = i => (i.vote_count ?? 0) >= 10 && i.vote_average > 0 ? i.vote_average : null;
export const ratingText = v => v == null ? null : v.toFixed(1).replace('.', ',');
const yearOf = i => { const d = i.release_date ?? i.first_air_date ?? ''; return d.length >= 4 ? +d.slice(0, 4) : null; };
const typeOf = isMovie => isMovie ? 'movie' : 'series';
export const tmdbKind = t => t.type === 'movie' ? 'movie' : 'tv';

const ids = new store.Cache('ids', 2500);
/** TMDB má v zoznamoch len vlastné ID, addony poznajú IMDb ID. Čo sa raz zistilo, sa pamätá. */
export const imdbOf = t => t.id ?? (t.tmdb ? ids.get(`${tmdbKind(t)}-${t.tmdb}`) : null) ?? null;
/** Film, ktorý už niekto videl. */
export const isSeen = t => { if (t.type !== 'movie') return false; const id = imdbOf(t), real = id && !id.startsWith('tt') ? links.get(id)?.imdb ?? id : id; return !!real && store.isWatched(real); };
/** Čo sa z filmov ukáže na Domove. Seriály ostávajú vždy. */
export const wanted = items => store.settings().hideWatched ? items.filter(t => !isSeen(t)) : items;
export const keyOf = t => t.id ?? `${tmdbKind(t)}-${t.tmdb}`;

export function fromTMDB(i, isMovie = i.media_type ? i.media_type !== 'tv' : i.title != null) {
  const name = [i.title, i.name, i.original_title, i.original_name].find(Boolean) ?? '?';
  return { id: null, tmdb: i.id, type: typeOf(isMovie), name, original: i.original_title ?? i.original_name ?? null, year: yearOf(i),
           poster: image(i.poster_path, 'w342'), wide: i.backdrop_path ?? null, rating: ratingOf(i), genres: i.genre_ids ?? [],
           overview: i.overview || null, language: i.original_language ?? null };
}

/** Cinemeta hodnotí do desať, Sosáč v percentách. Celé číslo do desať môže byť aj veľmi zlých 8 %, preto radšej nič. */
export function ratingValue(text, isOwn = false) {
  const s = text == null ? '' : String(text).replace(',', '.'), v = s && isFinite(s) ? +s : 0;
  if (!(v > 0 && v <= 100)) return null;
  return v > 10 ? v / 10 : isOwn && !s.includes('.') ? null : v;
}
/** „138 min“ alebo „2h18min“ */
export function minutes(text) {
  const n = (text ?? '').match(/\d+/g)?.map(Number);
  if (!n) return null;
  const total = /h/i.test(text) && n[0] < 10 ? n[0] * 60 + (n[1] ?? 0) : n[0];
  return total > 0 && total < 1000 ? total : null;
}
export function fromMeta(m) {
  // Titul s IMDb ID má hodnotenie odtiaľ, Sosáč má vlastné.
  const own = !m.id.startsWith('tt'), known = namesOf(m.id, m.name), rating = ratingValue(m.imdbRating, own);
  return { id: m.id, tmdb: null, type: m.type === 'series' ? 'series' : 'movie', kind: m.type, name: known.titles[0], original: known.titles.at(-1), raw: m.name,
           year: known.year ?? (parseInt(m.releaseInfo ?? '') || null), poster: m.poster, wide: m.background ?? null,
           rating: own ? rating : null, imdbRating: own ? null : rating, genres: [], addonGenres: m.genres ?? [], overview: m.description, runtime: minutes(m.runtime) };
}
export const fromSaved = m => ({ id: m.id, tmdb: null, type: m.type, name: namesOf(m.id, m.name).titles[0], original: null, raw: m.name,
                                 year: m.year ?? namesOf(m.id, m.name).year, poster: m.poster, wide: null, rating: null, genres: [], overview: null });
export const fromTarget = t => ({ ...fromSaved({ id: t.metaId, type: t.type, name: t.name, poster: t.poster, year: t.year }), name: t.localName ?? namesOf(t.metaId, t.name).titles[0] });

// MARK: Žánre a platformy

export const PLATFORMS = [[8, 'Netflix'], [337, 'Disney+'], [1899, 'Max'], [119, 'Prime Video'], [350, 'Apple TV+'], [1773, 'SkyShowtime']];
const MOVIES = [
  [28, 'Akčné', 'Akčný'], [16, 'Animované', 'Animovaný'], [12, 'Dobrodružné', 'Dobrodružný'], [99, 'Dokumentárne', 'Dokumentárny'], [18, 'Drámy', 'Dráma'],
  [14, 'Fantasy', 'Fantasy'], [36, 'Historické', 'Historický'], [27, 'Horory', 'Horor'], [10402, 'Hudobné', 'Hudobný'], [35, 'Komédie', 'Komédia'],
  [80, 'Krimi', 'Krimi'], [9648, 'Mysteriózne', 'Mysteriózny'], [10751, 'Rodinné', 'Rodinný'], [10749, 'Romantické', 'Romantický'], [878, 'Sci-fi', 'Sci-fi'],
  [10770, 'Televízne', 'Televízny'], [53, 'Thrillery', 'Thriller'], [10752, 'Vojnové', 'Vojnový'], [37, 'Westerny', 'Western']];
const SERIES = [
  [10759, 'Akčné a dobrodružné', 'Akčný a dobrodružný'], [16, 'Animované', 'Animovaný'], [10762, 'Detské', 'Detský'], [99, 'Dokumentárne', 'Dokumentárny'],
  [18, 'Drámy', 'Dráma'], [35, 'Komédie', 'Komédia'], [80, 'Krimi', 'Krimi'], [9648, 'Mysteriózne', 'Mysteriózny'], [10764, 'Reality show', 'Reality show'],
  [10751, 'Rodinné', 'Rodinný'], [10765, 'Sci-fi a fantasy', 'Sci-fi a fantasy'], [10763, 'Spravodajské', 'Spravodajský'], [10767, 'Talkshow', 'Talkshow'],
  [10766, 'Telenovely', 'Telenovela'], [10768, 'Vojnové a politické', 'Vojnový a politický'], [37, 'Westerny', 'Western']];
export const genres = isMovie => (isMovie ? MOVIES : SERIES).map(([id, name]) => [id, name]);
const seriesFor = { 28: 10759, 12: 10759, 878: 10765, 14: 10765, 10752: 10768 }, movieFor = { 10759: 28, 10765: 878, 10768: 10752, 10762: 10751 };
/** Ten istý žáner po prepnutí medzi filmami a seriálmi. Niektoré druhá strana nemá, napríklad horory. */
export const counterpart = (id, isMovie) => (isMovie ? MOVIES : SERIES).some(g => g[0] === id) ? id : (isMovie ? movieFor : seriesFor)[id] ?? null;
/** „Sci-fi, Dobrodružný“. Zvolený žáner je medzi nimi vždy, inak by titul v zozname vyzeral ako omyl. */
export function genreLine(list, isMovie, chosen, limit = 2) {
  const known = list.map(id => (isMovie ? MOVIES : SERIES).find(g => g[0] === id)).filter(Boolean), shown = known.slice(0, limit);
  const g = known.find(x => x[0] === chosen);
  if (g && !shown.includes(g) && shown.length) shown[shown.length - 1] = g;
  return shown.map(x => x[2]).join(', ') || null;
}
export const timeText = m => m < 60 ? `${m} min` : m % 60 ? `${Math.floor(m / 60)} h ${m % 60} min` : `${m / 60} h`;
/** „2025 · 2 h 18 min · Sci-fi, Dobrodružný“ */
export function factLine(t, { chosen, limit = 2, years } = {}) {
  const isMovie = t.type === 'movie';
  const genre = genreLine(t.genres ?? [], isMovie, chosen, limit) ?? (t.addonGenres?.length ? t.addonGenres.slice(0, limit).join(', ') : null);
  const length = isMovie ? (t.runtime ? timeText(t.runtime) : null) : t.seasons ? plural(t.seasons, 'séria', 'série', 'sérií') : null;
  return [years ?? t.year, length, genre].filter(Boolean).join('  ·  ');
}

// MARK: Všetko o jednom titule

/** Slovenský (inak český) názov a popis, všetky názvy, pod ktorými ho môže mať addon, a údaje k veľkému obrázku. */
function details(d, isMovie) {
  const text = (lang, f) => (d.translations?.translations ?? []).filter(t => t.iso_639_1 === lang && t.data).map(t => f(t.data)?.trim()).find(Boolean) ?? null;
  const original = d.original_title ?? d.original_name ?? null;
  // Prázdny preklad názvu znamená aj „rovnaký ako pôvodný“.
  const title = lang => text(lang, x => x.title ?? x.name) ?? (d.original_language === lang ? original : null);
  const sk = title('sk'), cs = title('cs'), seen = new Set();
  // Názvy v inom písme (japončina, azbuka) addony nepoznajú.
  const usable = s => /[A-Za-z]/.test(s) && !seen.has(plain(s)) && seen.add(plain(s));
  const names = [cs, sk, original, title('en')].filter(Boolean).filter(usable);
  const other = [...(d.alternative_titles?.titles ?? []), ...(d.alternative_titles?.results ?? [])];
  const aliases = ['CZ', 'SK', 'US', 'GB'].flatMap(c => other.filter(o => o.iso_3166_1 === c && o.title).map(o => o.title)).filter(usable).slice(0, 10);
  const clean = (list, min) => { const l = (list ?? []).filter(i => i.iso_639_1 == null && i.file_path); return (l.find(i => i.width >= min) ?? l[0])?.file_path ?? null; };
  const imdb = d.external_ids?.imdb_id ?? d.imdb_id;
  return {
    tmdb: d.id, type: typeOf(isMovie), name: sk ?? cs, overview: text('sk', x => x.overview) ?? text('cs', x => x.overview) ?? (d.overview || null),
    names, aliases, year: yearOf(d), votes: d.vote_count ?? 0, collection: d.belongs_to_collection?.id ?? null, rating: ratingOf(d),
    runtime: d.runtime > 0 ? d.runtime : null, seasons: d.number_of_seasons ?? null, genres: (d.genres ?? []).map(g => g.id),
    wide: d.backdrop_path ?? clean(d.images?.backdrops, 1280), poster: image(d.poster_path, 'w342'), language: d.original_language ?? null,
    imdb: imdb?.startsWith('tt') ? imdb : null, age: age.best(age.certifications(d)),
  };
}

const infoCache = new store.Cache('info', 250, 7);
async function titlePage(id, isMovie) {
  const key = `${isMovie ? 'movie' : 'tv'}-${id}`, known = infoCache.get(key);
  // Záznam zo staršej verzie nemá vek.
  if (known && 'age' in known) return known;
  const d = await get(key.replace('-', '/'), { append_to_response: 'translations,alternative_titles,images,external_ids,' + (isMovie ? 'release_dates' : 'content_ratings'), include_image_language: 'null' });
  const i = details(d, isMovie);
  if (i.imdb) ids.set(key, i.imdb);
  infoCache.set(key, i);
  return i;
}

const finds = new store.Cache('finds', 1500);
/** Titul podľa IMDb ID: { tmdb, isMovie } alebo null, keď ho TMDB nepozná. */
export async function find(imdb) {
  const known = finds.get(imdb);
  if (known) return known;
  const r = await get('find/' + imdb, { external_source: 'imdb_id', language: 'sk-SK' });
  const movie = r.movie_results?.[0], tv = r.tv_results?.[0];
  if (!movie && !tv) return null;
  const f = { tmdb: (movie ?? tv).id, isMovie: !!movie };
  finds.set(imdb, f);
  ids.set(`${movie ? 'movie' : 'tv'}-${f.tmdb}`, imdb);
  return f;
}

/** Pozretým filmom doplní ID z TMDB, aby ich Domov spoznal na plagátoch. Každému raz, výsledok sa pamätá. Vráti, či niečo pribudlo. */
let isIdentifying = false;
const unfound = new Set();
export async function identify() {
  if (isIdentifying || !store.tmdbKey()) return false;
  isIdentifying = true;
  let isNew = false;
  try {
    const todo = [...new Set(store.watchedFilms())].filter(id => !finds.get(id) && !unfound.has(id)).slice(0, 200);
    for (let i = 0; i < todo.length; i += 5) {
      await Promise.all(todo.slice(i, i + 5).map(async id => { if (await find(id)) isNew = true; else unfound.add(id); }));
      await new Promise(f => setTimeout(f, 200));
    }
  } catch { /* bez internetu sa skúsi nabudúce */ }
  isIdentifying = false;
  return isNew;
}

/** Titul podľa IMDb ID tak, ako ho dáva hľadanie; null = TMDB ho nepozná. */
export async function findItem(imdb) {
  const r = await get('find/' + imdb, { external_source: 'imdb_id', language: 'sk-SK' }).catch(() => null), movie = r?.movie_results?.[0], tv = r?.tv_results?.[0];
  return movie ? { ...movie, media_type: 'movie' } : tv ? { ...tv, media_type: 'tv' } : null;
}

const posters = new store.Cache('posters', 2500, 180);
/** Náhradný plagát z TMDB k titulu, ktorý má IMDb ID. null = bez kľúča, bez odpovede alebo ho TMDB nemá. */
export async function posterOf(t) {
  const id = t.id?.startsWith('tt') ? t.id.split(':')[0] : null;
  if (!id || !store.tmdbKey()) return null;
  const f = finds.get(id), known = posters.get(id) ?? (f && infoCache.get(`${f.isMovie ? 'movie' : 'tv'}-${f.tmdb}`)?.poster);
  if (known) return image(known, 'w342');
  const path = (await findItem(id))?.poster_path;
  if (path) posters.set(id, path);
  return image(path, 'w342');
}

/** Údaje o titule, alebo null (bez kľúča, bez odpovede či titul na TMDB nie je). */
export async function info(t) {
  if (!store.tmdbKey()) return null;
  try {
    if (t.tmdb) return await titlePage(t.tmdb, t.type === 'movie');
    let imdb = t.id;
    if (!imdb?.startsWith('tt')) imdb = (await link(t))?.imdb;
    if (!imdb) return null;
    const f = await find(imdb);
    return f && { ...await titlePage(f.tmdb, f.isMovie), imdb };
  } catch { return null; }
}
/** Údaje, ktoré už máme, bez otázky na internet. */
export function knownInfo(t) {
  if (t.tmdb) return infoCache.get(`${tmdbKind(t)}-${t.tmdb}`) ?? null;
  const f = t.id && finds.get(t.id.startsWith('tt') ? t.id : links.get(t.id)?.imdb);
  return f ? infoCache.get(`${f.isMovie ? 'movie' : 'tv'}-${f.tmdb}`) ?? null : null;
}
/** Titul doplnený o zistené údaje. */
export function filled(t, i) {
  if (!i) return t;
  const out = { ...t };
  for (const k of ['name', 'year', 'rating', 'runtime', 'seasons', 'overview', 'wide', 'language', 'poster', 'age']) out[k] = i[k] ?? t[k] ?? null;
  // Plagát ostáva ten zo zoznamu, aby sa pri otvorení nemenil.
  out.poster = t.poster ?? i.poster;
  if (i.genres?.length) out.genres = i.genres;
  out.tmdb = t.tmdb ?? i.tmdb;
  out.imdbRating = (i.imdb && ratings.get(i.imdb)) ?? t.imdbRating ?? null;
  return out;
}

const ratings = new store.Cache('ratings', 800, 7), rated = new Map();
/** Zistí hodnotenie z IMDb, má ho Cinemeta. Vráti, či pribudlo; filled() ho potom už doplní. */
export function loadRating(i) {
  const id = i?.imdb;
  if (!id || ratings.get(id)) return Promise.resolve(false);
  // Titul, ktorý hodnotenie nemá, sa od otvorenia Kina pýta len raz.
  if (!rated.has(id)) rated.set(id, (async () => {
    // Celý seriál by mal aj stovky častí, tento zoznam má len posledné.
    const r = await getJSON('https://v3-cinemeta.strem.io/' + (i.type === 'movie' ? `meta/movie/${id}.json` : `catalog/series/last-videos/lastVideosIds=${id}.json`));
    const m = r.meta ?? r.metasDetailed?.find(Boolean), v = m?.id === id ? ratingValue(m.imdbRating) : null;
    if (v) ratings.set(id, v);
    return !!v;
  })().catch(() => { rated.delete(id); return false; }));
  return rated.get(id);
}

/** IMDb ID titulu z TMDB (null = nemá ho alebo TMDB neodpovedal). */
export async function resolveIMDb(t) {
  const known = imdbOf(t);
  if (known?.startsWith('tt')) return known;
  const r = await get(`${tmdbKind(t)}/${t.tmdb}/external_ids`).catch(() => null);
  if (r?.imdb_id) ids.set(`${tmdbKind(t)}-${t.tmdb}`, r.imdb_id);
  return r?.imdb_id || null;
}

// MARK: Titul zo Sosáča → IMDb ID

const links = new store.Cache('links', 2000);
const unknown = new Set(), linking = new Map();
/** Prepojenie na IMDb: { imdb, season, episode }. V katalógoch epizód je položkou jedna konkrétna časť. */
export function link(t) {
  const known = links.get(t.id);
  if (known) return Promise.resolve(known);
  if (!t.id || t.id.startsWith('tt') || unknown.has(t.id) || !store.tmdbKey()) return Promise.resolve(null);
  if (!linking.has(t.id)) linking.set(t.id, makeLink(t).then(
    l => { if (l) links.set(t.id, l); else unknown.add(t.id); return l; }, () => null).finally(() => linking.delete(t.id)));
  return linking.get(t.id);
}
export const linksOf = target => Object.entries(links.all).filter(([, { v }]) => v.imdb === target.metaId
  && (v.episode == null || v.season === target.season && v.episode === target.episode))
  .map(([id, { v }]) => ({ id, isEpisode: v.episode != null })).sort((a, b) => b.isEpisode - a.isEpisode);

const alike = (a, b) => !(a > 0 && b > 0) || Math.abs(a - b) <= Math.max(6, Math.floor(Math.min(a, b) / 8));
async function makeLink(t) {
  const isMovie = t.type === 'movie';
  let raw = t.raw ?? t.name, release = null, runtime = t.runtime;
  if (!isMovie || parseName(raw).year == null) {
    const m = await addonMeta(t.type, t.id);
    if (!m) throw new Error('bez odpovede');
    raw = m.name; release = parseInt(m.releaseInfo ?? '') || null; runtime ??= minutes(m.runtime);
  }
  const p = parseName(raw), part = episodeIn(raw), year = p.year ?? release ?? t.year;
  if (!year || !p.titles.length) return null;
  const hit = await matchByName(p.titles, year, isMovie);
  if (!hit) return null;
  const i = await titlePage(hit.item.id, isMovie);
  if (isMovie && !hit.isSure && !alike(runtime, i.runtime) || !i.imdb) return null;
  // Bez zoznamu častí by sa seriál pod IMDb ID nedal pustiť.
  if (!isMovie && !(await addonMeta('series', i.imdb))?.videos?.length) return null;
  finds.set(i.imdb, { tmdb: i.tmdb, isMovie });
  return { imdb: i.imdb, season: part?.season ?? null, episode: part?.episode ?? null };
}

/** Titul s rovnakým názvom a rokom najviac o jeden vedľa. isSure = rovnako nazvaný film by sa sotva zhodoval aj v tomto. */
async function matchByName(names, year, isMovie) {
  const keys = new Set(names.map(plain).filter(Boolean));
  for (const name of names.slice(0, 2)) for (const y of [year, null]) {
    const q = { query: name, language: 'cs-CZ', include_adult: 'false' };
    if (y) q[isMovie ? 'year' : 'first_air_date_year'] = y;
    const hits = results(await get('search/' + (isMovie ? 'movie' : 'tv'), q)).map(item => {
      const own = new Set([item.title, item.name, item.original_title, item.original_name].filter(Boolean).map(plain));
      return { item, same: [...keys].filter(k => own.has(k)).length, exact: yearOf(item) === year, near: yearOf(item) == null || Math.abs(yearOf(item) - year) <= 1 };
    }).filter(h => h.same && h.near).sort((a, b) => b.same - a.same || b.exact - a.exact || (b.item.vote_count ?? 0) - (a.item.vote_count ?? 0));
    if (hits[0]) return { item: hits[0].item, isSure: hits[0].exact && (hits[0].same > 1 || (hits[0].item.vote_count ?? 0) >= 100) };
  }
  return null;
}

// MARK: Porovnanie súborov s titulom

const collection = (id, language) => get('collection/' + id, { language }).then(r => r.parts ?? [], e => { if (e.status === 404) return []; throw e; });

/** Názov bez čísla dielu a podnázvu: „Toy Story 5“ → „Toy Story“. */
export function seriesOf(name) {
  const i = name.search(/\s*:|\s+(?:[-–—]\s|\d{1,2}\b|[IVX]{1,4}\b|(?:[Pp]art|[Cc]hapter|[Ee]pisode|[Kk]apitola|[Čč]ás[tť])(?![\p{L}\p{N}]))/u);
  return i >= 2 ? name.slice(0, i) : name;
}

/** Poradie v sérii a filmy s podobným názvom. */
export function relatives(id, collections, found) {
  const names = new Map(), items = new Map(), parts = new Map();
  for (const i of [...collections.flat(), ...found]) {
    names.set(i.id, [...(names.get(i.id) ?? []), i.title ?? i.name, i.original_title ?? i.original_name].filter(Boolean));
    if (!items.has(i.id)) items.set(i.id, i);
  }
  for (const list of collections) {
    // Bez dátumu sú diely, ktoré sa ešte len chystajú.
    const sorted = [...list].sort((a, b) => (a.release_date || '9999') < (b.release_date || '9999') ? -1 : 1);
    for (const of of [i => i.title, i => i.original_title]) {
      const known = sorted.map(i => of(i) ? titleName(of(i)) : null);
      sorted.forEach((item, i) => parts.set(item.id, [...(parts.get(item.id) ?? []), ...seriesParts(i, known)]));
    }
  }
  const unique = l => [...new Map((l ?? []).map(p => [JSON.stringify(p), p])).values()];
  const inSeries = new Set(collections.flat().map(i => i.id)), seen = new Set([id]), others = [];
  for (const i of [...(collections[0] ?? []), ...found]) {
    if (seen.has(i.id)) continue;
    seen.add(i.id);
    // Filmy, ktoré takmer nikto nehodnotil, by len miatli: na TMDB sú aj amatérske „Avatar 2“.
    if (!inSeries.has(i.id) && (i.vote_count ?? 0) < 10) continue;
    others.push(knownTitle({ names: names.get(i.id), years: [yearOf(items.get(i.id))], votes: i.vote_count ?? 0, parts: unique(parts.get(i.id)) }));
  }
  return { parts: unique(parts.get(id)), others };
}

const relativesCache = new Map();
/** Porovná súbory s titulom podľa všetkého, čo vie TMDB. Bez kľúča alebo odpovede platí len názov z addonu. */
export async function matcher(t) {
  const i = await info({ id: t.metaId, type: t.type, name: t.name });
  if (!i) return basicMatcher(t);
  const key = `${i.type}-${i.tmdb}`;
  if (!relativesCache.has(key) && i.names.length) {
    const kind = i.type === 'movie' ? 'movie' : 'tv', name = seriesOf(i.names.at(-1));
    const search = language => get('search/' + kind, { query: name, language, include_adult: 'false' }).then(results);
    const list = language => i.collection ? collection(i.collection, language) : Promise.resolve([]);
    try {
      const [cs, sk, csParts, skParts] = await Promise.all([search('cs-CZ'), search('sk-SK'), list('cs-CZ'), list('sk-SK')]);
      relativesCache.set(key, relatives(i.tmdb, [csParts, skParts].filter(l => l.length), [...cs, ...sk]));
    } catch { /* bez príbuzných, nabudúce znova */ }
  }
  return basicMatcher(t, i, relativesCache.get(key));
}
export function basicMatcher(t, i = null, r = null) {
  const own = namesOf(t.metaId, t.name);
  return new TitleMatcher({
    wanted: knownTitle({ names: [...own.titles, t.localName, ...(i?.names ?? [])].filter(Boolean), aliases: i?.aliases ?? [], years: [t.year, own.year, i?.year],
                         votes: i?.votes ?? 0, parts: r?.parts ?? [], season: t.season ?? null }),
    others: r?.others ?? [], isSeries: t.type !== 'movie', season: t.season ?? null, episode: t.episode ?? null, runtime: i?.runtime ?? null });
}

// MARK: Objavovanie

export const SORTS = [['popular', 'Populárne'], ['rating', 'Najlepšie hodnotené'], ['newest', 'Najnovšie']];
/** Zoznam filmov alebo seriálov podľa platformy, žánru a poradia. Strany pribúdajú volaním more(). */
export class Discover {
  constructor({ isMovie = true, provider = null, genre = null, sort = 'popular', byLanguage = false, until = null, topic = null }) {
    Object.assign(this, { isMovie, provider, genre, sort, byLanguage, topic, languages: topic?.languages ?? ['sk', 'cs', 'en'], made: Date.now(), minutes: until && isMovie ? Math.max(SHORTEST, minutesTo(until)) : null, items: [], page: 0, pages: 1, lang: 0, loading: null, error: null });
  }
  get hasMore() { return this.page < this.pages || this.byLanguage && this.lang + 1 < this.languages.length; }
  more() { return this.loading ??= this.fetch().finally(() => { this.loading = null; }); }
  async fetch() {
    this.error = null;
    // Ak je jazyk (napr. SK) prázdny alebo malý, pokračuje sa rovno ďalším, nech sa zoznam nezasekne.
    for (let added = 0; added < 12 && this.hasMore;) {
      if (this.page >= this.pages) { this.lang++; this.page = 0; this.pages = 1; }
      try { added += await this.fetchPage(); } catch (e) { this.error = e; return; }
    }
  }
  async fetchPage() {
    const { isMovie, sort } = this, date = isMovie ? 'primary_release_date' : 'first_air_date';
    const q = { ...SK, page: this.page + 1, sort_by: { popular: 'popularity.desc', rating: 'vote_average.desc', newest: date + '.desc' }[sort] };
    if (sort === 'rating') q['vote_count.gte'] = 300;
    if (sort === 'newest') { q[date + '.lte'] = today(); q['vote_count.gte'] = 10; }
    if (this.topic) Object.assign(q, topics.query(this.topic, sort));
    if (this.byLanguage) q.with_original_language = this.languages[this.lang];
    if (this.genre) q.with_genres = this.genre;
    if (this.minutes) { q['with_runtime.gte'] = SHORTEST; q['with_runtime.lte'] = this.minutes; }
    if (this.provider) Object.assign(q, { with_watch_providers: this.provider, watch_region: 'SK', with_watch_monetization_types: 'flatrate' });
    const r = await get('discover/' + (isMovie ? 'movie' : 'tv'), q);
    this.page = r.page;
    this.pages = Math.min(r.total_pages, 500);
    const seen = new Set(this.items.map(t => t.tmdb)), fresh = results(r).filter(i => i.poster_path && !seen.has(i.id)).map(i => fromTMDB(i, isMovie));
    this.items.push(...fresh);
    return fresh.length;
  }
}

// MARK: Podobné filmy a návrhy

/** Zoradí kandidátov: zhoda žánrov, kvalita, podobná éra a rovnaký režisér. */
export function rankSimilar(source, pools, byDirector = new Set(), limit = 20) {
  const seen = new Set([source.id]), genres = new Set((source.genres ?? []).map(g => g.id)), year = yearOf(source);
  return pools.flat().filter(i => !seen.has(i.id) && seen.add(i.id)).filter(i => (i.vote_count ?? 0) >= 50 && i.poster_path).map(i => {
    let score = new Set((i.genre_ids ?? []).filter(g => genres.has(g))).size * 3 + (i.vote_average ?? 0) * 0.8;
    if (year && yearOf(i) && Math.abs(year - yearOf(i)) <= 10) score += 2;
    if (byDirector.has(i.id)) score += 5;
    return { i, score };
  }).sort((a, b) => b.score - a.score || (b.i.vote_count ?? 0) - (a.i.vote_count ?? 0)).slice(0, limit).map(x => x.i);
}

/** K detailu: ďalšie diely série, podobné filmy a ľudia. */
export async function around(tmdb, isMovie) {
  const d = await get(`${isMovie ? 'movie' : 'tv'}/${tmdb}`, { language: 'sk-SK', append_to_response: isMovie ? 'credits,recommendations,similar' : 'aggregate_credits' });
  const people = peopleOf(d, isMovie);
  if (!isMovie) return { people, series: null, similar: [] };
  const director = d.credits?.crew?.find(c => c.job === 'Director')?.id;
  const [byDirector, col] = await Promise.all([
    director ? get('discover/movie', { ...SK, with_crew: director, sort_by: 'vote_count.desc' }).then(results).catch(() => []) : [],
    d.belongs_to_collection ? get('collection/' + d.belongs_to_collection.id, { language: 'sk-SK' }).catch(() => null) : null]);
  const all = (col?.parts ?? []).filter(p => p.id !== d.id && p.poster_path).sort((a, b) => (a.release_date || '9999') < (b.release_date || '9999') ? -1 : 1);
  const mine = d.release_date ?? '', later = all.filter(p => (p.release_date || '9999') > mine), parts = [...later, ...all.filter(p => !later.includes(p))];
  const isPart = new Set(parts.map(p => p.id));
  const similar = rankSimilar(d, [results(d.recommendations), results(d.similar), byDirector].map(l => l.filter(i => !isPart.has(i.id))), new Set(byDirector.map(i => i.id)));
  return { people, series: parts.length ? { name: col.name, items: parts.map(p => fromTMDB(p, true)) } : null, similar: similar.map(p => fromTMDB(p, true)) };
}

/** Návrhy k jednému titulu z histórie: najbližšie ďalšie diely a podobné. */
export async function suggestions(t) {
  let isMovie = t.type === 'movie', tmdb = t.tmdb;
  if (!tmdb) {
    const imdb = t.id.startsWith('tt') ? t.id : (await link(t))?.imdb, f = imdb && await find(imdb);
    if (!f) return [];
    ({ tmdb, isMovie } = f);
  }
  const d = await get(`${isMovie ? 'movie' : 'tv'}/${tmdb}`, { language: 'sk-SK', append_to_response: 'recommendations,similar' });
  let next = [];
  if (d.belongs_to_collection && d.release_date) next = (await collection(d.belongs_to_collection.id, 'sk-SK'))
    .filter(p => p.poster_path && p.release_date > d.release_date && p.release_date <= today()).sort((a, b) => a.release_date < b.release_date ? -1 : 1).slice(0, 3);
  const isNext = new Set(next.map(p => p.id)), pools = [results(d.recommendations), results(d.similar)].map(l => l.filter(i => !isNext.has(i.id)));
  return [...next.map(p => ({ ...fromTMDB(p, true), note: 'ďalší diel' })), ...rankSimilar(d, pools).map(p => fromTMDB(p, isMovie))];
}

/** Ďalší diel filmovej série, ktorý už vyšiel a ešte nebol pozretý, ako cieľ na prehranie. Inak null. Podľa FilmSequel.swift. */
export async function sequel(imdb) {
  if (!store.tmdbKey() || !imdb?.startsWith('tt')) return null;
  const f = await find(imdb), series = f?.isMovie && (await titlePage(f.tmdb, true)).collection;
  if (!series) return null;
  const parts = await collection(series, 'sk-SK'), mine = parts.find(p => p.id === f.tmdb)?.release_date;
  if (!mine) return null;
  for (const p of parts.filter(p => p.id !== f.tmdb && p.poster_path && p.release_date > mine && p.release_date <= today()).sort((a, b) => a.release_date < b.release_date ? -1 : 1)) {
    const t = fromTMDB(p, true), id = await resolveIMDb(t);
    if (id && !store.isWatched(id)) return { metaId: id, type: 'movie', name: p.original_title || t.name, poster: t.poster, videoId: id, season: null, episode: null, year: t.year, localName: t.name, next: null };
  }
  return null;
}

// MARK: Ľudia

function peopleOf(d, isMovie) {
  const credits = isMovie ? d.credits : d.aggregate_credits, seen = new Set();
  const makers = isMovie ? (credits?.crew ?? []).filter(c => c.job === 'Director').map(c => ({ ...c, role: 'Réžia' })) : (d.created_by ?? []).map(c => ({ ...c, role: 'Tvorca seriálu' }));
  const cast = (credits?.cast ?? []).slice(0, 15).map(c => ({ ...c, role: c.character || c.roles?.[0]?.character || null }));
  return [...makers.slice(0, 3), ...cast].filter(p => p.name && !seen.has(p.id) && seen.add(p.id)).map(p => ({ id: p.id, name: p.name, role: p.role, photo: image(p.profile_path, 'w185') }));
}

/** Filmografia od najznámejších. Vynechá relácie, kde človek vystupuje sám za seba, a krátke hosťovanie v seriáloch. */
export async function person(id) {
  const r = await get(`person/${id}/combined_credits`, { language: 'sk-SK' }), seen = new Set(), out = [];
  const add = (c, role) => {
    if (!c.poster_path || (c.genre_ids ?? []).some(g => g === 10767 || g === 10763 || g === 10764) || seen.has(c.media_type + c.id)) return;
    seen.add(c.media_type + c.id);
    out.push({ votes: c.vote_count ?? 0, title: { ...fromTMDB(c), note: role } });
  };
  for (const c of r.crew ?? []) if (c.job === 'Director') add(c, 'réžia');
  for (const c of r.cast ?? []) {
    if (/(?<!\p{L})(?:self|himself|herself)(?!\p{L})/iu.test(c.character ?? '') || c.media_type === 'tv' && c.episode_count < 3) continue;
    add(c, c.character || null);
  }
  return out.sort((a, b) => b.votes - a.votes || (b.title.year ?? 0) - (a.title.year ?? 0)).map(x => x.title);
}

// MARK: Hľadanie

const words = s => tokens(fold(s).toLowerCase());
/** Filmy a seriály podľa slovenského, českého aj pôvodného názvu a ľudia podľa mena. */
export async function search(query) {
  if (!store.tmdbKey()) return { titles: [], people: [], peopleFirst: false };
  const hits = results(await get('search/multi', { ...SK, query })), wanted = words(query), titles = [], people = [];
  let peopleFirst = false;
  hits.forEach((h, i) => {
    if (h.media_type !== 'person') { if (h.poster_path && (h.media_type === 'movie' || h.media_type === 'tv')) titles.push(h); return; }
    const name = words(h.name ?? ''), matches = wanted.every(w => name.some(n => n.startsWith(w)));
    // Menovci bez fotky a ľudia, ktorí hľadané slovo v mene nemajú, by len zavadzali.
    if (!name.length || !(i === 0 || matches && h.profile_path) || people.length >= 10) return;
    if (i === 0 || wanted.length >= 2) peopleFirst = true;
    const films = (h.known_for ?? []).map(k => k.title ?? k.name).filter(Boolean).slice(0, 2);
    people.push({ id: h.id, name: h.name, role: films.join(', ') || null, photo: image(h.profile_path, 'w185') });
  });
  return { titles, people, peopleFirst };
}

/** Výsledky TMDB a za nimi tituly, ktoré majú len addony. */
export function mergeSearch(titles, metas) {
  const known = new Map(), key = (n, movie) => (movie ? 'm:' : 's:') + plain(n), out = [];
  const isKnown = (names, movie, year) => names.some(n => (known.get(key(n, movie)) ?? []).some(y => y == null || year == null || Math.abs(y - year) <= 1));
  const add = (names, movie, year) => { for (const n of new Set(names)) known.set(key(n, movie), [...(known.get(key(n, movie)) ?? []), year]); };
  for (const i of titles) {
    const t = fromTMDB(i);
    out.push(t);
    add([i.title, i.name, i.original_title, i.original_name].filter(Boolean), t.type === 'movie', t.year);
  }
  for (const m of metas) {
    if (m.type !== 'movie' && m.type !== 'series' || titles.length && m.id.startsWith('tt')) continue;
    const t = fromMeta(m), names = namesOf(m.id, m.name).titles;
    if (isKnown(names, t.type === 'movie', t.year)) continue;
    add(names, t.type === 'movie', t.year);
    out.push(t);
  }
  return out;
}
