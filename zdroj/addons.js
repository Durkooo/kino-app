// Addony (protokol Stremio). Prenesené z AddonClient.swift, Models.swift a SourceBridge.swift.
import { fold } from './rules.js';
import * as store from './store.js';
import * as sosac from './sosac.js';

/** Cinemeta zabudovaná v Kine: zoznamy na Domov, hľadanie a časti seriálov. Kto má aj jej addon, používa ten. Prenesené z Cinemeta.swift. */
const cinemetaList = (type, id, name, ...extra) => ({ type, id, name, extra: extra.map(name => ({ name })) });
export const CINEMETA = { url: 'https://v3-cinemeta.strem.io/manifest.json', manifest: { id: 'com.linvo.cinemeta', name: 'Cinemeta', resources: ['catalog', 'meta'], types: ['movie', 'series'], idPrefixes: ['tt'], catalogs: [
  cinemetaList('movie', 'top', 'Populárne', 'search', 'skip'), cinemetaList('series', 'top', 'Populárne', 'search', 'skip'), cinemetaList('movie', 'imdbRating', 'Odporúčané', 'skip'), cinemetaList('series', 'imdbRating', 'Odporúčané', 'skip')] } };
const usesOwnCinemeta = () => !store.addons().some(a => a.manifest.id === CINEMETA.manifest.id);

export class HTTPError extends Error { constructor(status) { super('HTTP ' + status); this.status = status; } }

export async function getJSON(url, { timeout = 15_000, headers } = {}) {
  const r = await fetch(url, { headers, signal: AbortSignal.timeout(timeout), credentials: 'omit', referrerPolicy: 'no-referrer' });
  if (!r.ok) throw new HTTPError(r.status);
  return r.json();
}

/** Výsledok, alebo null, keď nepríde včas či zlyhá. */
export const within = (seconds, promise) => Promise.race([promise.catch(() => null), new Promise(r => setTimeout(r, seconds * 1000, null))]);

// MARK: Adresy

/** Prijme aj stremio:// odkazy. */
export function normalizeURL(text) {
  let s = text.trim().replace(/^stremio:\/\//i, 'https://');
  if (!/^https?:\/\//i.test(s)) s = 'https://' + s;
  try { const u = new URL(s); return u.hostname.includes('.') || u.hostname === 'localhost' ? u.href : null; } catch { return null; }
}

/** Adresa bez /manifest.json a osobitne jej nastavenia (napr. ?userId=…), ktoré patria ku každej otázke. */
function parts(manifestURL) {
  const u = new URL(manifestURL), query = u.search;
  u.search = ''; u.hash = '';
  return [u.href.replace(/\/manifest\.json$/, ''), query];
}
const enc = s => encodeURIComponent(s).replaceAll('%3A', ':');

export function resourceURL(manifestURL, resource, type, id, extras = []) {
  const [base, query] = parts(manifestURL);
  const extra = extras.length ? '/' + extras.map(([k, v]) => `${enc(k)}=${enc(String(v))}`).join('&') : '';
  return `${base}/${resource}/${enc(type)}/${enc(id)}${extra}.json${query}`;
}

// MARK: Manifest

const resourceOf = (m, name) => {
  const r = (m.resources ?? []).find(x => (typeof x === 'string' ? x : x?.name) === name);
  return r && (typeof r === 'string' ? { name: r } : r);
};
export const has = (m, resource) => !!resourceOf(m, resource);
export function supports(m, resource, type, id) {
  const r = resourceOf(m, resource);
  if (!r) return false;
  const types = r.types ?? m.types, prefixes = r.idPrefixes ?? m.idPrefixes;
  return !(types && !types.includes(type)) && !(prefixes?.length && !prefixes.some(p => id.startsWith(p)));
}
/** Je to vlastné ID tohto addonu (Sosáč: „sosac2_…“)? */
const owns = (m, id) => [...(m.idPrefixes ?? []), ...(m.resources ?? []).flatMap(r => r?.idPrefixes ?? [])].some(p => p !== 'tt' && id.startsWith(p));

const required = c => [...(c.extra ?? []).filter(e => e.isRequired).map(e => e.name), ...(c.extraRequired ?? [])];
const isHome = c => !required(c).length;
const isSearch = c => ((c.extra ?? []).some(e => e.name === 'search') || (c.extraSupported ?? []).includes('search')) && required(c).every(n => n === 'search');

export async function install(text) {
  const url = normalizeURL(text);
  if (!url) throw new Error('Toto nie je adresa addonu.');
  let manifest;
  try { manifest = await getJSON(url); } catch { throw new Error('Addon neodpovedal. Skontrolujte adresu.'); }
  if (!manifest?.id || !Array.isArray(manifest.resources)) throw new Error('Na tejto adrese nie je addon.');
  const list = store.addons(), i = list.findIndex(a => a.manifest.id === manifest.id), addon = { url, manifest };
  store.setAddons(i < 0 ? [...list, addon] : list.map((a, k) => k === i ? addon : a));
  return addon;
}

/** Nainštaluje addony podľa adries; ktorý neodpovie, sa skúsi znova pri ďalšom spustení. */
export async function installAll(urls) {
  const found = await Promise.all(urls.map(async u => {
    const url = normalizeURL(u);
    if (!url) return null;
    const m = await getJSON(url).catch(() => null);
    return { url, manifest: m?.id && Array.isArray(m.resources) ? m : null };
  }));
  const ok = found.filter(a => a?.manifest);
  store.write('waiting', found.filter(a => a && !a.manifest).map(a => a.url));
  if (ok.length) store.setAddons(ok.filter((a, i) => ok.findIndex(b => b.manifest.id === a.manifest.id) === i));
  return { ok: ok.length, missing: found.length - ok.length };
}
export async function retryWaiting() {
  const urls = store.read('waiting', []);
  if (!urls.length) return;
  store.write('waiting', []);
  for (const u of urls) await install(u).catch(() => store.write('waiting', [...store.read('waiting', []), u]));
}

// MARK: Otázky

const metas = r => (Array.isArray(r?.metas) ? r.metas : []).filter(m => typeof m?.id === 'string').map(cleanMeta);
const str = x => typeof x === 'string' && x ? x : null;
function cleanMeta(m) {
  return {
    id: m.id, type: str(m.type) ?? 'movie', name: str(m.name) ?? '', poster: str(m.poster), background: str(m.background), description: str(m.description),
    releaseInfo: str(m.releaseInfo) ?? str(m.year), runtime: str(m.runtime), genres: Array.isArray(m.genres) ? m.genres.filter(str) : [],
    imdbRating: m.imdbRating != null ? String(m.imdbRating) : null, videos: Array.isArray(m.videos) ? m.videos.filter(v => str(v?.id)).map(cleanVideo) : null,
  };
}
const cleanVideo = v => ({ id: v.id, title: str(v.title) ?? str(v.name), season: Number.isInteger(v.season) ? v.season : 1, episode: v.episode ?? v.number ?? 0,
                           released: str(v.released), thumbnail: str(v.thumbnail), overview: str(v.overview) ?? str(v.description) });

export async function catalogPage(addon, cat, { search, skip = 0 } = {}) {
  if (addon === sosac.ADDON) return sosac.catalogPage(cat, { search, skip });
  const extras = [];
  if (search) extras.push(['search', search]);
  if (skip > 0) extras.push(['skip', skip]);
  const r = await getJSON(resourceURL(addon.url, 'catalog', cat.type, cat.id, extras)), all = metas(r);
  return { items: all.filter((m, i) => all.findIndex(x => x.id === m.id) === i), count: r?.metas?.length ?? 0 };
}
/** Odkiaľ žiadať ďalšiu stranu. Sosáč má strany po 100, no na niektorých pár titulov chýba. */
export const nextSkip = (skip, count) => skip + (count >= 90 && count < 100 ? 100 : count);

const metaOf = async (addon, type, id) => {
  if (addon === sosac.ADDON) return sosac.meta(id);
  const r = await getJSON(resourceURL(addon.url, 'meta', type, id));
  return r?.meta?.id ? cleanMeta(r.meta) : null;
};
const metaCache = new Map();
/** Údaje o titule a časti seriálu. */
export async function meta(type, id) {
  const key = type + id, hit = metaCache.get(key);
  if (hit && Date.now() - hit.t < 30 * 60_000) return hit.v;
  // Sosáč vždy, aj bez účtu: tituly z neho ostali v histórii a v Mojom zozname.
  for (const addon of [...store.addons(), ...(usesOwnCinemeta() ? [CINEMETA] : []), sosac.ADDON].filter(a => supports(a.manifest, 'meta', type, id))) {
    const m = await metaOf(addon, type, id).catch(() => null);
    if (m) {
      if (metaCache.size > 60) metaCache.clear();
      metaCache.set(key, { t: Date.now(), v: m });
      return m;
    }
  }
  return null;
}

const streamList = async (addon, type, id) => {
  if (addon === sosac.ADDON) return sosac.streamList(id);
  const r = await getJSON(resourceURL(addon.url, 'stream', type, id), { timeout: 20_000 });
  return (Array.isArray(r?.streams) ? r.streams : []).filter(s => s && typeof s === 'object');
};

const TYPES = { movie: 'Filmy', series: 'Seriály', channel: 'Kanály', tv: 'TV' };
export const typeLabel = t => TYPES[t] ?? t.charAt(0).toUpperCase() + t.slice(1);
/** Zoznamy dávajú addony. Kto addon Cinemeta alebo Sosáč nemá, dostane ich zo vstavaných (zo Sosáča po prihlásení). */
const catalogAddons = () => [...(usesOwnCinemeta() ? [CINEMETA] : []), ...store.addons(), ...(sosac.account.isReady && !store.addons().some(a => owns(a.manifest, 'sosac2_')) ? [sosac.ADDON] : [])];
/** Katalógy na Domov v zvolenom poradí, aj skryté. Zoznam, ktorý pribudol neskôr, ide na koniec. */
export function allCatalogs() {
  const { order } = store.layout(), place = new Map(order.map((id, i) => [id, i]));
  return everyCatalog().map((c, i) => [place.get(c.id) ?? order.length + i, c]).sort((a, b) => a[0] - b[0]).map(x => x[1]);
}
export const homeCatalogs = () => { const { hidden } = store.layout(); return allCatalogs().filter(c => !hidden.includes(c.id)); };
const everyCatalog = () => catalogAddons().flatMap(a => (a.manifest.catalogs ?? []).filter(isHome)
  .map(c => ({ addon: a, cat: c, id: `${a.manifest.id}/${c.type}/${c.id}`, title: `${c.name ?? c.id} · ${typeLabel(c.type)}` })));
export const searchCatalogs = () => catalogAddons().flatMap(a => (a.manifest.catalogs ?? []).filter(isSearch).map(c => ({ addon: a, cat: c })));
export const sourceAddons = () => store.addons().filter(a => has(a.manifest, 'stream'));

// MARK: Názvy v addonoch s vlastným ID (Sosáč)

export const plain = s => fold(s).toLowerCase().replace(/[^\p{L}\p{N}]/gu, '');
const partEnd = /\s*-\s*\d{1,3}x\d{1,4}\s*$/;

/** „Zapomenutý ostrov - (Forgotten Island) - EN, CZ - (2026)“ → názvy [CZ, originál] a rok. */
export function parseName(name) {
  let text = name.replace(partEnd, ''), year = null;
  const y = /\((\d{4})\)\s*$/.exec(text);
  if (y) { year = +y[1]; text = text.slice(0, y.index); }
  const p = text.split(' - ').map(x => x.trim()), titles = [];
  if (p[0]) titles.push(p[0]);
  for (const x of p.slice(1)) if (x.startsWith('(') && x.endsWith(')')) titles.push(x.slice(1, -1));
  return { titles, year };
}
/** „Chirurgové - (Grey's Anatomy) - CZ - (2005) - 23x5“ → séria 23, časť 5 */
export function episodeIn(name) {
  const m = partEnd.exec(name), n = m?.[0].match(/\d+/g);
  return n?.length === 2 ? { season: +n[0], episode: +n[1] } : null;
}
export function namesOf(id, name) {
  if (id?.startsWith('tt')) return { titles: [name], year: null };
  const p = parseName(name);
  return p.titles.length ? p : { titles: [name], year: p.year };
}

// MARK: Zdroje

/** Rovnaký názov (ktorýkoľvek zo známych) a rok najviac o jeden vedľa. */
export function exactMatch(items, names, year) {
  const want = new Set(names.map(plain).filter(Boolean));
  const hits = items.filter(i => {
    const p = parseName(i.name);
    return [...p.titles, ...(i.aliases ?? [])].some(t => want.has(plain(t))) && !(year != null && p.year != null && Math.abs(year - p.year) > 1);
  });
  return hits.find(i => year != null && parseName(i.name).year === year) ?? hits[0] ?? null;
}
/** Názov sa začína hľadaným alebo naopak, ale len pri presnom roku a dosť dlhom názve. */
export function looseMatch(items, names, year) {
  if (year == null) return null;
  const want = names.map(plain).filter(n => n.length >= 5);
  return items.find(i => {
    const p = parseName(i.name);
    return p.year === year && [...p.titles, ...(i.aliases ?? [])].map(plain).some(n => want.some(w => n.startsWith(w) || w.startsWith(n) && n.length >= 5));
  }) ?? null;
}
const shortened = name => {
  const out = [':', ' - ', ' – '].filter(s => name.includes(s)).map(s => name.slice(0, name.indexOf(s)));
  if (/^the /i.test(name)) out.push(name.slice(4));
  return out.map(s => s.trim()).filter(s => s.length >= 2);
};

/** Zdroje z jedného addonu. Ak nepozná IMDb ID, titul nájde podľa názvu a roka.
 *  links = vlastné ID titulu, ktoré už poznáme; info = prísľub s údajmi z TMDB (názvy a rok). */
export async function streams(addon, target, { links = [], info = Promise.resolve(null) } = {}) {
  const { type, videoId } = target, m = addon.manifest;
  let failed = false;
  if (supports(m, 'stream', type, videoId)) {
    const s = await streamList(addon, type, videoId).catch(() => null);
    if (s?.length) return { streams: s };
    failed = s == null;
  }
  if (!videoId.startsWith('tt')) return { streams: [], failed };
  const r = await bridge(addon, target, links, info);
  return { ...r, failed: failed || r.failed };
}

async function bridge(addon, target, links, info) {
  const m = addon.manifest;
  // Titul otvorený z katalógu tohto addonu: jeho ID už poznáme, netreba ho hľadať.
  for (const own of links) {
    if (!owns(m, own.id)) continue;
    const r = await sourcesOf(addon, target, own.id, own.isEpisode, target.name);
    if (r.streams.length) return r;
  }
  const cat = (m.catalogs ?? []).find(c => c.type === target.type && isSearch(c));
  if (!cat) return { streams: [], note: 'addon nemá vyhľadávanie' };
  let names = [target.name], year = target.year ?? null, failed = false;
  const results = [], asked = new Set();
  const ask = async q => {
    const key = plain(q);
    if (asked.size >= 6 || asked.has(key)) return null;
    asked.add(key);
    try {
      const { items } = await catalogPage(addon, cat, { search: q });
      results.push(...items);
      return exactMatch(items, names, year);
    } catch { failed = true; return null; }
  };
  // Bez roka by sa mohol nájsť starší film s rovnakým názvom.
  if (year == null) year = (await info)?.year ?? null;
  let hit = await ask(target.name);
  if (!hit) {
    names = [...names, ...((await info)?.names ?? [])];
    hit = exactMatch(results, names, year);
    for (const q of [...names, ...names.flatMap(shortened)]) { if (hit) break; hit = await ask(q); }
  }
  hit ??= looseMatch(results, names, year);
  const shown = target.localName ?? target.name;
  if (!hit) return { streams: [], failed, note: failed ? `neodpovedal pri hľadaní „${shown}“` : `„${shown}“${year ? ` (${year})` : ''} sa nenašlo` };
  return sourcesOf(addon, target, hit.id, false, hit.name);
}

async function sourcesOf(addon, target, id, isEpisode, name) {
  if (target.type === 'series' && !isEpisode) {
    const full = await metaOf(addon, 'series', id).catch(() => null);
    const v = full?.videos?.find(x => x.season === target.season && x.episode === target.episode);
    if (!v) return { streams: [], note: `seriál nájdený, ale časť S${target.season}E${target.episode} nie` };
    const s = await streamList(addon, 'series', v.id).catch(() => null);
    return { streams: s ?? [], note: s?.length ? null : 'časť nájdená, ale bez zdrojov', failed: !s };
  }
  const s = await streamList(addon, target.type, id).catch(() => null);
  return { streams: s ?? [], note: s?.length ? null : `titul nájdený („${name}“), ale bez zdrojov`, failed: !s };
}
