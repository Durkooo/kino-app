// Zdroje k filmu alebo časti: hľadanie vo všetkých addonoch, triedenie, náhrada nefunkčného a titulky.
// Prenesené z Language.swift (RankedStreams), SourceSearch.swift, Failover.swift, Subtitles.swift a NewEpisodes.swift.
import * as store from './store.js';
import * as addons from './addons.js';
import * as tmdb from './tmdb.js';
import * as speed from './speed.js';
import * as builtin from './builtin.js';
import { ADDON as SOSAC } from './sosac.js';
import { MATCH } from './match.js';
import { reasonsFor } from './care.js';
import { timed } from './calm.js';
import { LANG, Q, langBadge, classify, classifyTrack, subtitleLanguages, detectQuality, estimateQuality, qualityLabel, formatSize, sizeIn, isTooBig,
         fromCinema, audioFormat, playRisk, lines, plural } from './rules.js';

// MARK: Triedenie

const file = /\.(mkv|avi|mp4|m4v|ts|m2ts|mov|wmv|mpe?g|webm)\s*$/i;
/** Názov súboru, ak ho addon uvádza. Bez neho (Sosáč) titul určil sám addon. */
const fileNameOf = s => s.behaviorHints?.filename || [s.title, s.description, s.name].filter(x => typeof x === 'string').flatMap(lines).find(l => file.test(l)) || null;
const lastPart = url => { try { return decodeURIComponent(new URL(url).pathname.split('/').pop()); } catch { return null; } };
const number = x => { const n = typeof x === 'string' ? parseFloat(x) : x; return Number.isFinite(n) ? n : null; };

/** Podľa čoho sa spozná ten istý súbor v addone aj vo vstavanom zdroji: Webshare má názov súboru, Sosáč „CZ - HD“. */
function twin(s, addon) {
  const own = builtin.ALL.find(b => b.isAddon(addon.manifest.name)), text = own?.ADDON === SOSAC ? s.title ?? s.name : own && fileNameOf(s);
  return typeof text !== 'string' ? null : own.ADDON === SOSAC ? 'sosac ' + text.split(' - ').slice(0, 2).join(' - ').toLowerCase() : text.toLowerCase();
}

/** Podľa čoho sa ten istý súbor spozná nabudúce aj v iPhone. Adresa videa sa stále mení. */
function identityOf(s, addon, label, quality, size) {
  const same = twin(s, addon);
  return same ? (same.startsWith('sosac ') ? same : 'webshare ' + same) : `${addon.manifest.name} ${label ? label.toLowerCase() : `${quality} ${Math.trunc(size ?? 0)}`}`;
}

/** reasonOf = dôvod, pre ktorý bol súbor pri tomto videu nahlásený; taký sa sám nepustí, ale dá sa vrátiť. groups = [{ addon, streams }]; title = TitleMatcher, alebo null, keď všetky zdroje patria k titulu.
 *  Poradie: SK, CZ, EN, neoznačené; potom istota prehratia, plynulosť na nameranom pripojení (speeds) a kvalita.
 *  Skryje sa iný jazyk, torrenty, 4K a súbory od 20 GB. Čo z addonu Webshare alebo Sosáč našiel aj vstavaný zdroj, čaká v copies ako náhrada. */
export function rank(groups, title = null, speeds = null, reasonOf = () => null) {
  const out = { items: [], unsure: [], others: [], hiddenSD: [], cannot: [], copies: [], reported: [], isSeries: title?.isSeries ?? false, otherLanguage: 0, unsupported: 0, tooBig: 0 };
  const all = [], copies = [], own = new Map(), places = {};
  let n = 0;
  // Čo našiel vstavaný Webshare a Sosáč, aj s veľkosťou. Miesto v poradí im ostáva po addone.
  for (const g of groups) if (builtin.of(g.addon)) for (const s of g.streams) { const k = twin(s, g.addon); if (k && !own.has(k)) own.set(k, number(s.behaviorHints?.videoSize)); }
  for (const g of groups) g.streams.forEach((s, i) => {
    n++;
    const isOwn = !!builtin.of(g.addon), known = isOwn ? s.known : null;
    if (typeof s.url !== 'string' || !isOwn && !/^https?:/i.test(s.url)) { out.unsupported++; return; }
    const parts = [s.name, s.title, s.description, s.behaviorHints?.filename ?? lastPart(s.url)].filter(x => typeof x === 'string');
    const size = number(s.behaviorHints?.videoSize) ?? sizeIn(parts), name = fileNameOf(s), key = twin(s, g.addon);
    let lang = classify(parts, g.addon.manifest.name);
    // Čo názov neprezradil, vie samotné video.
    if (known?.lang != null && (lang === LANG.unknown || known.lang <= LANG.cz && known.lang < lang)) lang = known.lang;
    const isCopy = !isOwn && own.has(key) && (own.get(key) == null || size == null || Math.abs(own.get(key) - size) < own.get(key) * 0.1);
    const match = title && name ? title.judge(name, size, known?.duration ?? null) : MATCH.right;
    // Koľko je skrytých, zaujíma len pri zdrojoch, ktoré k titulu patria.
    const counts = match === MATCH.other || isCopy ? 0 : 1;
    if (lang === LANG.other) { out.otherLanguage += counts; return; }
    const stated = known?.quality ?? detectQuality(parts);
    if (stated > Q.fullHD || isTooBig(size, parts)) { out.tooBig += counts; return; }
    const quality = stated === Q.unknown ? estimateQuality(parts, size, out.isSeries) : stated;
    let risk = playRisk(parts, s.url);
    // Formát zvuku podľa videa je istejší než podľa názvu; AVI neprehrá ani s dobrým zvukom.
    if (known?.risk != null) risk = playRisk([/\.\w+$/.exec(name ?? '')?.[0] ?? ''], '') || known.risk;
    // Stránka nevie k videu pridať vlastné hlavičky.
    if (Object.keys(s.behaviorHints?.proxyHeaders?.request ?? {}).length) risk = Math.max(risk, 1);
    const label = String(s.behaviorHints?.filename ?? s.title ?? s.name ?? '').slice(0, 120), identity = identityOf(s, g.addon, label, quality, size), reason = reasonOf(identity);
    if (reason && isCopy) return;
    if (isCopy) places[key] = Math.min(places[key] ?? n, n);
    (reason ? out.reported : isCopy ? copies : all).push({ identity, reason, isOwn, n: isOwn ? places[key] ?? n : n, id: `${g.addon.manifest.id}#${i}`, addon: g.addon.manifest.name, url: s.url, lang, quality, isEstimate: quality !== stated, match, size,
               audio: audioFormat(parts), subtitles: subtitleLanguages(parts), cinema: fromCinema(parts), risk, isHeavy: speed.isHeavy(speeds, size, g.addon.manifest.name, out.isSeries, known?.duration), filename: name ?? (isOwn ? null : lastPart(s.url)), ownSubtitles: Array.isArray(s.subtitles) ? s.subtitles : [],
               label,
               text: lines([s.title, s.description, s.behaviorHints?.filename, s.name].find(x => typeof x === 'string' && x.trim()) ?? '').map(l => l.trim()).filter(Boolean).join(' · ') });
  });
  // Keď sa nestíha žiadny, najmenej sa seká ten najmenší.
  const order = l => [...l].sort((a, b) => a.lang - b.lang || a.risk - b.risk || a.isHeavy - b.isHeavy || a.isHeavy && a.size - b.size || b.quality - a.quality || a.isEstimate - b.isEstimate || a.n - b.n);
  out.reported = order(out.reported);
  out.copies = order(copies.filter(s => s.risk < 2));
  out.cannot = order(all.filter(s => s.risk === 2 && s.match !== MATCH.other));
  const can = all.filter(s => s.risk < 2), better = [];
  out.others = order(can.filter(s => s.match === MATCH.other));
  // Lepšie než SD môže byť pri neistých súboroch aj to, čo k titulu patrí určite.
  const visible = l => {
    const cinema = l.filter(s => s.cinema), sd = l.filter(s => !s.cinema && s.quality === Q.sd), hd = l.filter(s => !s.cinema && s.quality !== Q.sd);
    better.push(...hd);
    const hasDubbing = better.some(s => s.lang <= LANG.cz), showSD = s => !better.length || !hasDubbing && s.lang <= LANG.cz;
    out.hiddenSD.push(...order(sd.filter(s => !showSD(s))));
    return [...order(hd), ...order(sd.filter(showSD)), ...order(cinema)];
  };
  out.items = visible(can.filter(s => s.match === MATCH.right));
  out.unsure = visible(can.filter(s => s.match === MATCH.unsure));
  return out;
}
export const EMPTY = rank([]);

export const hintOf = s => ({ addon: s.addon, lang: s.lang, quality: s.quality, label: s.label });
function best(r, hint) {
  // Súbor, ktorý si človek pri titule už vybral, platí vždy, aj nahrávka z kina.
  const same = hint?.label && [...r.items, ...r.unsure, ...r.others].find(s => builtin.isSameAddon(s.addon, hint.addon) && s.label === hint.label);
  if (same) return [same, 100];
  let items = r.items.filter(s => !s.cinema);
  // Addon hľadá podľa čísla titulu. Vstavaný zdroj len podľa slov, tam by neistý súbor bol najskôr iný seriál.
  if (!items.length && r.isSeries) items = r.unsure.filter(s => !s.cinema && !s.isOwn);
  if (!hint) return [items[0] ?? null, 0];
  let found = [null, -Infinity];
  for (const s of items) {
    const n = (s.lang === hint.lang ? 8 : 0) + (builtin.isSameAddon(s.addon, hint.addon) ? 4 : 0) + (s.quality === hint.quality ? 2 : 0) - s.risk - (s.isHeavy ? 7 : 0);
    if (n > found[1]) found = [s, n];
  }
  return found;
}
/** Zdroj na automatické spustenie: ten istý ako naposledy, inak najpodobnejší, inak prvý v poradí. */
export const pick = (r, hint) => best(r, hint)[0];
/** Rovnaký addon, jazyk aj kvalita ako naposledy: na pomalšie addony už netreba čakať. */
export const isCloseMatch = (r, hint) => !!hint && best(r, hint)[1] >= 14;
/** Z čoho sa vyberá náhrada za nefunkčný zdroj. Nahrávka z kina ani iný film náhradou nie sú. */
export const poolOf = (r, match) => match === MATCH.other ? [] : [...r.items, ...r.unsure, ...r.hiddenSD, ...r.copies].filter(s => !s.cinema && s.match <= match);

const qualityOf = s => { const l = qualityLabel(s.quality); return l && (s.isEstimate ? 'asi ' + l : l); };
/** „Full HD · 8,4 GB · 5.1 · titulky CZ“ */
export const summary = s => [s.cinema ? 'Nahrávka z kina' : qualityOf(s) ?? 'Neuvedená kvalita', s.size != null ? formatSize(s.size) : null, s.audio,
  s.subtitles.length ? 'titulky ' + s.subtitles.map(langBadge).join(', ') : null].filter(Boolean).join(' · ');
/** „Slovenský dabing · Full HD · 4,2 GB“; slovenský film dabing nemá. */
export function headline(s, original) {
  const sound = { [LANG.sk]: !original || original === 'sk' ? 'Slovenský zvuk' : 'Slovenský dabing', [LANG.cz]: !original || original === 'cs' ? 'Český zvuk' : 'Český dabing',
                  [LANG.en]: 'Anglický zvuk' }[s.lang] ?? 'Neuvedený jazyk';
  return [sound, ...(s.cinema ? ['nahrávka z kina'] : [qualityOf(s), s.size != null ? formatSize(s.size) : null])].filter(Boolean).join(' · ');
}
export const hiddenNote = r => {
  const p = [[r.otherLanguage, 'v iných jazykoch'], [r.unsupported, 'bez priameho odkazu (torrenty)'], [r.tooBig, 'v 4K alebo od 20 GB'], [r.hiddenSD.length, 'v SD']]
    .filter(([n]) => n).map(([n, t]) => `${n} ${t}`);
  return p.length ? `Skryté: ${p.join(', ')}.` : null;
};

// MARK: Náhrada za zdroj, ktorý nejde

export class Failover {
  static max = 6;
  tried = new Set(); attempts = 0; byAddon = {}; blocked = new Set();
  get exhausted() { return this.attempts >= Failover.max; }
  failed(s) { this.attempts++; this.tried.add(s.id); this.byAddon[s.addon] = (this.byAddon[s.addon] ?? 0) + 1; }
  /** Z tohto zdroja sa teraz neprehrá nič, napr. pre účet bez VIP. */
  block(s) { this.blocked.add(s.id.split('#')[0]); }
  /** Súbor nezlyhal, len sa už nemá ponúknuť. */
  skip(s) { this.tried.add(s.id); }
  isFresh(s) { return !this.tried.has(s.id) && !this.blocked.has(s.id.split('#')[0]); }
  /** Zdroj chvíľu hral, takže predošlé zlyhania sa už nerátajú do limitu. */
  played() { this.attempts = 0; }
  /** Najprv rovnaký jazyk, potom druhý dabing (aj v SD), až potom ostatné. Addon, z ktorého zlyhali už dva zdroje, ide na koniec. */
  next(pool, lang) {
    const penalty = s => (s.quality === Q.sd ? 2 : 0) + s.risk * 3 + (s.lang === lang ? 0 : lang <= LANG.cz && s.lang <= LANG.cz ? 1 : 4) + ((this.byAddon[s.addon] ?? 0) >= 2 ? 10 : 0);
    let best = null;
    for (const s of pool) if (this.isFresh(s) && (!best || penalty(s) < penalty(best))) best = s;
    return best;
  }
}

// MARK: Hľadanie

/** Kde sa hľadajú zdroje: addony a po nich vstavané zdroje, do ktorých je zariadenie prihlásené. */
export const searched = () => [...addons.sourceAddons(), ...builtin.ready().map(s => s.ADDON)];

/** Hľadá vo všetkých addonoch naraz; onChange sa zavolá po každej odpovedi. */
class SourceSearch {
  streams = EMPTY; notes = []; isLate = false; isDone = false; isComplete = true; finished = 0; #listeners = new Set();
  /** Zoradí známe zdroje znova, napr. po nahlásení súboru. */
  rerank = () => {};

  constructor(target) { this.run(target); }

  /** Ohlási sa hneď a potom po každej zmene. Vráti funkciu, ktorá odber zruší. */
  watch(f) { this.#listeners.add(f); f(this); return () => this.#listeners.delete(f); }
  #changed() { for (const f of [...this.#listeners]) f(this); }

  async run(target) {
    const list = searched(), groups = [], notes = [];
    const compares = list.length && ['movie', 'series'].includes(target.type);
    // Kým neodpovie TMDB, súbory sa porovnávajú len s názvom z addonu.
    let title = compares ? tmdb.basicMatcher(target) : null;
    const update = () => { this.streams = timed('triedenie súborov', () => rank(groups.filter(Boolean), title, speed.current(), reasonsFor(target.videoId))); this.notes = notes.filter(Boolean); this.#changed(); };
    this.rerank = update;
    const late = setTimeout(() => { this.isLate = true; this.#changed(); }, 6000);
    const known = tmdb.info({ id: target.metaId, type: target.type, name: target.name }), links = tmdb.linksOf(target);
    await Promise.all([
      compares && addons.within(8, tmdb.matcher(target)).then(m => { if (m) { title = m; update(); } }),
      ...list.map(async (addon, i) => {
        const name = addon.manifest.name, own = builtin.of(addon), r = await addons.within(25, own ? own.streams(target, known, links) : addons.streams(addon, target, { links, info: known }));
        if (r?.streams.length) groups[i] = { addon, streams: r.streams };
        else notes[i] = `${name}: ${r ? r.note ?? 'žiadne zdroje' : 'neodpovedal'}`;
        if (!r || r.failed) this.isComplete = false;
        update();
      })]);
    clearTimeout(late);
    this.isDone = true;
    this.finished = Date.now();
    this.#changed();
    this.#listeners.clear();
  }
  /** Bežiace alebo čerstvé a úplné. Odkazy na videá časom prestávajú platiť a po výpadku addonu sa hľadá odznova. */
  get isUsable() { return !this.isDone || this.isComplete && this.streams.items.length + this.streams.reported.length > 0 && Date.now() - this.finished < 10 * 60_000; }
}
const searches = new Map();
/** Hľadanie začne už detail a „Prehrať“ sa k nemu len pridá. */
export function searchFor(target, fresh = false) {
  for (const [k, s] of searches) if (!s.isUsable) searches.delete(k);
  const key = [target.videoId, target.name, target.year, store.speed()?.date, ...builtin.ready().flatMap(s => Object.values(s.account.stored())), ...store.addons().map(a => a.url)].join('|');
  if (fresh || !searches.has(key)) searches.set(key, new SourceSearch(target));
  return searches.get(key);
}

// MARK: Titulky z internetu

const SUBTITLES = 'https://opensubtitles-v3.strem.io';
const SK = ['slk', 'slo', 'sk', 'svk', 'slovak', 'slovenčina', 'slovencina'], CZ = ['cze', 'ces', 'cz', 'cs', 'czech', 'čeština', 'cestina'];
export function sortSubtitles(items, perLanguage = 8) {
  const seen = new Set(), out = { sk: [], cz: [] };
  for (const s of items) {
    if (typeof s?.url !== 'string' || !/^https?:/.test(s.url) || seen.has(s.url)) continue;
    seen.add(s.url);
    const lang = String(s.lang ?? '').toLowerCase(), known = classifyTrack(lang);
    if (SK.includes(lang) || known === LANG.sk) out.sk.push(s.url);
    else if (CZ.includes(lang) || known === LANG.cz) out.cz.push(s.url);
  }
  return [...out.sk.slice(0, perLanguage).map((url, i) => ({ url, lang: LANG.sk, label: `Slovenské ${i + 1}` })),
          ...out.cz.slice(0, perLanguage).map((url, i) => ({ url, lang: LANG.cz, label: `České ${i + 1}` }))];
}
/** Titulky z internetu a z addonov ako [{ url, lang }], ešte neroztriedené. */
export async function findSubtitles(target, filename) {
  const urls = [SUBTITLES + '/manifest.json', ...store.addons().filter(a => addons.has(a.manifest, 'subtitles')).map(a => a.url)];
  const extras = filename ? [['filename', filename]] : [];
  const lists = await Promise.all([...new Set(urls)].map(u => addons.getJSON(addons.resourceURL(u, 'subtitles', target.type, target.videoId, extras)).then(r => r?.subtitles ?? [], () => [])));
  return lists.flat();
}
export async function loadSubtitles(url) {
  const r = await fetch(url, { signal: AbortSignal.timeout(15_000), credentials: 'omit', referrerPolicy: 'no-referrer' });
  if (!r.ok) throw new addons.HTTPError(r.status);
  return parseSubtitles(decode(await r.arrayBuffer()));
}
/** Staršie české a slovenské titulky bývajú v kódovaní Windows. */
function decode(data) {
  try { return new TextDecoder('utf-8', { fatal: true }).decode(data); } catch { return new TextDecoder('windows-1250').decode(data); }
}
const time = s => { const m = /(?:(\d+):)?(\d{1,2}):(\d{1,2})[.,](\d{1,3})/.exec(s); return m ? (+(m[1] ?? 0)) * 3600 + +m[2] * 60 + +m[3] + +m[4].padEnd(3, '0') / 1000 : null; };
/** SRT, VTT aj jednoduché ASS → [{ from, to, text }] podľa času. */
export function parseSubtitles(raw) {
  const text = raw.replace(/^\uFEFF/, '').replace(/\r\n?/g, '\n'), out = [];
  if (/^\[Script Info\]/m.test(text)) {
    for (const l of text.split('\n')) {
      if (!l.startsWith('Dialogue:')) continue;
      const f = l.slice(9).split(','), from = time(f[1]), to = time(f[2]);
      if (from != null && to != null) out.push({ from, to, text: f.slice(9).join(',').replace(/\\N/gi, '\n') });
    }
  } else {
    for (const block of text.split(/\n[ \t]*\n/)) {
      const rows = block.split('\n'), i = rows.findIndex(r => r.includes('-->'));
      if (i < 0) continue;
      const [a, b] = rows[i].split('-->'), from = time(a), to = time(b);
      if (from != null && to != null) out.push({ from, to, text: rows.slice(i + 1).join('\n') });
    }
  }
  return out.map(c => ({ ...c, text: c.text.replace(/<[^>]*>|\{[^}]*\}/g, '').replace(/&nbsp;/g, ' ').replace(/&lt;/g, '<').replace(/&gt;/g, '>').replace(/&amp;/g, '&').trim() }))
    .filter(c => c.text && c.to > c.from).sort((a, b) => a.from - b.from);
}

// MARK: Časti seriálov

const isAfter = (s1, e1, s2, e2) => s1 !== s2 ? s1 > s2 : e1 > e2;
/** Ďalšia už odvysielaná časť. Špeciály (séria 0) sa do bežného poradia nemiešajú. */
export function nextEpisode(season, episode, videos, day = tmdb.today()) {
  let found = null;
  for (const v of videos ?? []) {
    if ((season === 0) !== (v.season === 0) || !isAfter(v.season, v.episode, season, episode)) continue;
    if (v.released && v.released.slice(0, 10) > day || found && !isAfter(found.season, found.episode, v.season, v.episode)) continue;
    found = { videoId: v.id, season: v.season, episode: v.episode };
  }
  return found;
}
const days = (a, b) => Math.round((Date.parse(b) - Date.parse(a)) / 86_400_000);
export const ago = (day, now = tmdb.today()) => { const n = days(day, now); return n <= 0 ? 'dnes' : n === 1 ? 'včera' : `pred ${n} dňami`; };
/** „zajtra“, „v piatok 1. 1.“, „8. 3. 2027“ */
export function airs(day, now = tmdb.today()) {
  const n = days(now, day), d = new Date(day + 'T12:00:00Z'), date = `${d.getUTCDate()}. ${d.getUTCMonth() + 1}.`;
  if (n === 1) return 'zajtra';
  if (!(n > 1 && n < 7)) return `${date} ${d.getUTCFullYear()}`;
  return `${['v nedeľu', 'v pondelok', 'v utorok', 'v stredu', 'vo štvrtok', 'v piatok', 'v sobotu'][d.getUTCDay()]} ${date}`;
}
/** Ešte neodvysielané časti jednej série: videoId → „v piatok 1. 1.“ alebo null, keď dátum nie je známy. */
export function upcoming(videos, now = tmdb.today()) {
  const out = new Map();
  for (const v of [...videos].sort((a, b) => a.episode - b.episode)) {
    if (v.released?.length >= 10) { const d = v.released.slice(0, 10); if (d > now) out.set(v.id, airs(d, now)); }
    else if (out.size && v.season !== 0) out.set(v.id, null);
  }
  return out;
}

/** Seriály s nevidenou novou časťou za posledných 21 dní, najnovšie prvé. */
export async function newEpisodes() {
  const now = tmdb.today(), from = new Date(Date.now() - 21 * 86_400_000).toISOString().slice(0, 10), followed = new Map(), since = Date.now() - 180 * 86_400_000;
  for (const m of store.list()) if (m.type === 'series') followed.set(m.id, m);
  for (const p of Object.values(store.progress()).sort((a, b) => b.updated - a.updated)) {
    if (p.type === 'series' && p.updated > since && !p.dismissed && !followed.has(p.metaId)) followed.set(p.metaId, { id: p.metaId, type: 'series', name: p.localName ?? p.name, poster: p.poster, year: p.year });
  }
  const cache = store.read('news', {}), offered = new Set(store.resumeItems().map(r => r.target.videoId)), hidden = new Set(store.read('hiddenNews', [])), out = [];
  const list = [...followed.values()].slice(0, 40), fresh = {};
  await Promise.all([0, 1, 2, 3].map(async k => {
    for (let i = k; i < list.length; i += 4) {
      const m = list[i], old = cache[m.id];
      if (old && Date.now() - old.t < 3 * 3_600_000) { fresh[m.id] = old; continue; }
      const full = await addons.meta('series', m.id);
      if (!full) { if (old) fresh[m.id] = old; continue; }
      fresh[m.id] = { t: Date.now(), episodes: (full.videos ?? []).filter(v => v.season > 0 && v.released?.slice(0, 10) >= from && v.released.slice(0, 10) <= now)
        .map(v => ({ videoId: v.id, season: v.season, episode: v.episode, day: v.released.slice(0, 10) })).sort((a, b) => a.season - b.season || a.episode - b.episode) };
    }
  }));
  store.write('news', fresh);
  for (const m of list) {
    const eps = (fresh[m.id]?.episodes ?? []).filter(e => e.day >= from && !hidden.has(e.videoId) && !store.isWatched(e.videoId));
    if (!eps.length || offered.has(eps[0].videoId)) continue;
    out.push({ title: tmdb.fromSaved(m), season: eps[0].season, episode: eps[0].episode, videoIds: eps.map(e => e.videoId), day: eps.map(e => e.day).sort().at(-1),
               note: eps.length === 1 ? `S${eps[0].season}E${eps[0].episode} · ${ago(eps[0].day, now)}` : plural(eps.length, 'nová časť', 'nové časti', 'nových častí') });
  }
  return out.sort((a, b) => a.day < b.day ? 1 : -1);
}
