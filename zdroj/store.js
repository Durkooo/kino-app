// Čo si web pamätá v tomto prehliadači. Nič z toho neopúšťa zariadenie, len sa použije pri otázkach na addony a TMDB.
import { calm, timed } from './calm.js';

const PREFIX = 'kino.';
const listeners = new Set();
/** Ohlási každú zmenu zoznamu, histórie, addonov alebo nastavení. */
export const onChange = f => { listeners.add(f); return () => listeners.delete(f); };
const changed = what => listeners.forEach(f => f(what));

const memory = new Map();
export function read(key, fallback) {
  if (memory.has(key)) return memory.get(key);
  let v = fallback;
  try { v = JSON.parse(localStorage.getItem(PREFIX + key)) ?? fallback; } catch { /* poškodený záznam */ }
  memory.set(key, v);
  return v;
}
export function write(key, value) {
  memory.set(key, value);
  try { localStorage.setItem(PREFIX + key, JSON.stringify(value)); return true; } catch { return false; }
}
export const forget = key => { memory.delete(key); try { localStorage.removeItem(PREFIX + key); } catch { /* nič */ } };

/** Pamäť s obmedzeným počtom záznamov: najstaršie zmiznú. Zapisuje sa naraz, nie po každej zmene. */
export class Cache {
  constructor(key, limit, days = Infinity) { Object.assign(this, { key, limit, age: days * 86_400_000, timer: null }); }
  get all() { return read(this.key, {}); }
  get(id) { const e = this.all[id]; return e && Date.now() - e.t < this.age ? e.v : undefined; }
  set(id, v) {
    this.all[id] = { t: Date.now(), v };
    // Zápis stoviek záznamov trvá aj desiatky milisekúnd, preto počká, kým sa chvíľu nič nezisťuje a nikto sa nehýbe.
    clearTimeout(this.timer);
    this.since ??= Date.now();
    this.timer = setTimeout(() => calm(1500).then(() => unsaved.has(this) && this.save()), Date.now() - this.since > 30_000 ? 0 : 3000);
    unsaved.add(this);
  }
  save() {
    clearTimeout(this.timer);
    this.timer = this.since = null;
    unsaved.delete(this);
    timed('zápis do pamäte', () => write(this.key, Object.fromEntries(Object.entries(this.all).sort((a, b) => b[1].t - a[1].t).slice(0, this.limit))));
  }
}
const unsaved = new Set(), saveAll = () => { for (const c of [...unsaved]) c.save(); };
globalThis.addEventListener?.('pagehide', saveAll);
globalThis.document?.addEventListener?.('visibilitychange', () => document.visibilityState === 'hidden' && saveAll());

// MARK: Addony, kľúč a nastavenia

export const addons = () => read('addons', []);
export const setAddons = list => { write('addons', list); changed('addons'); };
export const tmdbKey = () => read('tmdb', '');
export const setTmdbKey = v => { write('tmdb', v.trim()); changed('tmdb'); };
/** place = poloha titulkov (-1 celkom dole až 2), night = pokojný zvuk, hideWatched = pozreté filmy na Domove nie sú */
export const settings = () => ({ subtitles: 2, fullscreen: true, place: 0, night: false, hideWatched: false, ...read('settings', {}) });
export const setSetting = (k, v) => { write('settings', { ...settings(), [k]: v }); changed('settings'); if (k === 'hideWatched') changed('lists'); };
/** Nameraná rýchlosť zdrojov: { date, sources: { názov addonu: bity za sekundu } } */
export const speed = () => read('speed', null);
export const setSpeed = v => { if (v) write('speed', v); else forget('speed'); changed('speed'); };
/** Prihlásenie do Webshare z iPhonu: { login, key }, kde key je odtlačok hesla. */
export const webshare = () => read('webshare', null);
/** Prihlásenie na Streamuj.tv, kde sú videá zo Sosáča, v rovnakom tvare. */
export const sosac = () => read('sosac', null);
export const signOut = key => { forget(key); forgetPlan(key); changed(key); };
/** Do kedy platí predplatné: { webshare: { ends, checked, isPaid } }. Posledný deň a po konci už server dni nepovie, vtedy ostáva, čo je známe. */
export const plans = () => read('plans', {});
export function savePlan(key, { isPaid, days }) {
  write('plans', { ...plans(), [key]: { ends: days > 0 ? Date.now() + days * 86_400_000 : plans()[key]?.ends ?? null, checked: Date.now(), isPaid } });
  changed('plans');
}
const forgetPlan = key => { const { [key]: _, ...rest } = plans(); write('plans', rest); };
export const touchPlans = () => changed('plans');

/** Poradie a skryté zoznamy na Domove podľa ID zoznamu. Prázdne = tak, ako ich dávajú addony. */
export const layout = () => ({ order: [], hidden: [], ...read('lists', {}) });
export const setLayout = v => { write('lists', v); changed('lists'); };

/** Nahlásené súbory: { kľúč: [dôvod, kedy] } */
export const reports = () => read('reports', {});
export function setReport(key, reason) {
  const { [key]: _, ...rest } = reports();
  write('reports', Object.fromEntries(Object.entries(reason ? { ...rest, [key]: [reason, Date.now()] } : rest).sort((a, b) => b[1][1] - a[1][1]).slice(0, 500)));
  changed('reports');
}
export const searches = () => read('searches', []);
export const rememberSearch = q => write('searches', [q, ...searches().filter(x => x.toLowerCase() !== q.toLowerCase())].slice(0, 10));

export function eraseAll() {
  for (const k of Object.keys(localStorage)) if (k.startsWith(PREFIX)) localStorage.removeItem(k);
  memory.clear();
  changed('all');
}

// MARK: Môj zoznam

export const list = () => read('list', []);
export const isSaved = id => !!id && list().some(m => m.id === id);
export function toggleSaved(item) {
  const has = isSaved(item.id);
  write('list', has ? list().filter(m => m.id !== item.id) : [{ ...item, added: Date.now() }, ...list()]);
  changed('list');
  return !has;
}

// MARK: História

/** Dopozerané. Film aj vtedy, keď sa zavrel počas záverečných titulkov. */
export const fraction = p => p.duration > 0 ? Math.min(p.position / p.duration, 1) : 0;
export const isDone = p => fraction(p) >= 0.95 || p.type === 'movie' && fraction(p) >= 0.9 && p.duration - p.position <= 600;
export const progress = () => read('progress', {});
export const progressOf = videoId => progress()[videoId];
export const isWatched = videoId => { const p = progressOf(videoId); return p ? isDone(p) : watchedArchive().has(videoId); };
let archive = [null, null];
const watchedArchive = () => { const ids = read('watched', []); if (archive[0] !== ids) archive = [ids, new Set(ids)]; return archive[1]; };
/** IMDb ID všetkých pozretých filmov, posledné prvé. */
export const watchedFilms = () => [...Object.values(progress()).filter(p => p.type === 'movie' && isDone(p)).sort((a, b) => b.updated - a.updated).map(p => p.metaId), ...watchedArchive()].filter(id => /^tt\d+$/.test(id));
export const lastOf = metaId => Object.values(progress()).filter(p => p.metaId === metaId).sort((a, b) => b.updated - a.updated)[0];
export const resumeAt = videoId => { const p = progressOf(videoId); return p && fraction(p) < 0.95 ? p.position : 0; };
/** Zdroj naposledy použitý pri tomto videu, inak pri celom seriáli. */
export const hintFor = t => progressOf(t.videoId)?.source ?? lastOf(t.metaId)?.source ?? null;

export function record(target, position, duration, source, next) {
  if (!isFinite(position) || !isFinite(duration) || duration <= 0) return;
  const all = progress(), old = all[target.videoId], wasDone = old && isDone(old);
  all[target.videoId] = {
    ...target, position, duration, updated: Date.now(), year: target.year ?? old?.year ?? null,
    source: source ?? old?.source ?? null, next: next ?? old?.next ?? null, localName: target.localName ?? old?.localName ?? null,
  };
  saveProgress(all);
  // Dopozeraný film v zozname na neskôr už nemá čo robiť.
  if (!wasDone && isDone(all[target.videoId]) && target.type === 'movie' && isSaved(target.metaId)) {
    write('list', list().filter(m => m.id !== target.metaId));
    changed('list');
  }
  changed('progress');
}

/** Hral iný film, než mal. Kam sa v ňom došlo, k tomuto titulu nepatrí. */
export function undo(target, old) {
  const all = progress(), p = old ?? all[target.videoId];
  if (!p) return;
  all[target.videoId] = { ...p, ...(old ? {} : { position: 0, source: null }), updated: Date.now() };
  saveProgress(all);
  changed('progress');
}

function saveProgress(all) {
  const rows = Object.values(all).sort((a, b) => b.updated - a.updated);
  if (rows.length > 300) {
    // Staršie dopozerané ostanú ako fajka.
    const old = rows.slice(300).filter(isDone).map(p => p.videoId);
    write('watched', [...new Set([...read('watched', []), ...old])].slice(-4000));
    write('progress', Object.fromEntries(rows.slice(0, 300).map(p => [p.videoId, p])));
  } else write('progress', all);
}

/** Skryje titul z „Pokračovať v pozeraní“, kým sa znova nepustí. */
export function dismiss(metaId) {
  const p = lastOf(metaId);
  if (!p) return;
  progress()[p.videoId] = { ...p, dismissed: true, updated: Date.now() };
  write('progress', progress());
  changed('progress');
}

/** Rozpozerané filmy a seriály, najnovšie prvé. Pri dopozeranej časti sa ponúkne ďalšia. */
export function resumeItems(all = progress()) {
  const groups = new Map();
  for (const p of Object.values(all).sort((a, b) => b.updated - a.updated)) {
    if (!groups.has(p.metaId)) groups.set(p.metaId, []);
    groups.get(p.metaId).push(p);
  }
  const unfinished = p => ({ target: targetOf(p), fraction: fraction(p), remaining: Math.max(0, p.duration - p.position) });
  const pick = rows => {
    for (const p of rows) {
      if (p.dismissed) return null;
      if (isDone(p)) {
        if (!p.next) return null;
        const started = all[p.next.videoId];
        if (started) {
          if (isDone(started)) return null;
          if (started.position > 30) return unfinished(started);
        }
        return { target: { ...targetOf(p), ...p.next }, fraction: null, remaining: null };
      }
      if (p.position > 30) return unfinished(p);
      // Len pár sekúnd: rozhodne starší záznam toho istého titulu.
    }
    return null;
  };
  return [...groups.values()].map(pick).filter(Boolean);
}

export const targetOf = ({ metaId, type, name, poster, videoId, season, episode, year, localName }) =>
  ({ metaId, type, name, poster, videoId, season, episode, year, localName });

/** Titul zo Sosáča dostal IMDb ID: história aj miesto v zozname prejdú pod neho. */
export function adopt(own, link, names) {
  if (own === link.imdb) return;
  const all = progress();
  let moved = false;
  for (const p of Object.values(all)) {
    if (p.metaId !== own) continue;
    const s = p.season ?? link.season, e = p.episode ?? link.episode;
    if (p.type === 'series' && (s == null || e == null)) continue;
    const video = (a, b) => `${link.imdb}:${a}:${b}`;
    const n = { ...p, metaId: link.imdb, videoId: p.type === 'series' ? video(s, e) : link.imdb, name: names.at(-1) ?? p.name,
                localName: p.localName ?? names[0] ?? null };
    if (p.type === 'series') Object.assign(n, { season: s, episode: e, next: p.next && { ...p.next, videoId: video(p.next.season, p.next.episode) } });
    if ((all[n.videoId]?.updated ?? 0) < p.updated) all[n.videoId] = n;
    delete all[p.videoId];
    moved = true;
  }
  if (moved) { write('progress', all); changed('progress'); }
  if (isSaved(own)) {
    write('list', list().map(m => m.id === own ? { ...m, id: link.imdb, name: names[0] ?? m.name } : m)
      .filter((m, i, a) => a.findIndex(x => x.id === m.id) === i));
    changed('list');
  }
}

// MARK: Prenos z iPhonu

/** Kľúč nahradí, zoznam a históriu zlúči (novší záznam vyhráva). Vráti, koľko čoho pribudlo. */
export function importData(d) {
  const text = x => typeof x === 'string' && x ? x : null, num = x => Number.isFinite(x) ? x : null;
  const type = x => x === 'series' ? 'series' : 'movie';
  if (text(d.tmdb)) write('tmdb', d.tmdb);
  const accounts = ['webshare', 'sosac'].filter(k => text(d[k]?.login) && text(d[k]?.key));
  for (const k of accounts) { if (read(k, null)?.login !== d[k].login) forgetPlan(k); write(k, { login: d[k].login, key: d[k].key }); }
  const texts = x => Array.isArray(x) ? x.filter(text) : [];
  if (typeof d.hideWatched === 'boolean') write('settings', { ...settings(), hideWatched: d.hideWatched });
  if (d.lists) write('lists', { order: texts(d.lists.order), hidden: texts(d.lists.hidden) });
  if (Array.isArray(d.reports)) write('reports', { ...Object.fromEntries(d.reports.filter(r => Array.isArray(r) && text(r[0]) && text(r[1])).map(([k, v]) => [k, [v, Date.now()]])), ...reports() });
  let films = 0, seen = 0;
  const saved = [...list()];
  for (const m of Array.isArray(d.list) ? d.list : []) {
    if (!text(m?.id) || saved.some(x => x.id === m.id)) continue;
    saved.push({ id: m.id, type: type(m.type), name: text(m.name) ?? '', poster: text(m.poster), year: num(m.year), added: num(m.added) ?? 0 });
    films++;
  }
  write('list', saved);
  const all = progress();
  for (const p of Array.isArray(d.progress) ? d.progress : []) {
    if (!text(p?.videoId) || !text(p.metaId) || (all[p.videoId]?.updated ?? 0) >= (p.updated ?? 0)) continue;
    const next = p.next && text(p.next.videoId) ? { videoId: p.next.videoId, season: num(p.next.season), episode: num(p.next.episode) } : null;
    const s = p.source, source = s && text(s.addon) ? { addon: s.addon, lang: num(s.lang), quality: num(s.quality), label: text(s.label) ?? '' } : null;
    all[p.videoId] = {
      videoId: p.videoId, metaId: p.metaId, type: type(p.type), name: text(p.name) ?? '', localName: text(p.localName), poster: text(p.poster),
      season: num(p.season), episode: num(p.episode), year: num(p.year), position: num(p.position) ?? 0, duration: num(p.duration) ?? 0,
      updated: num(p.updated) ?? 0, dismissed: !!p.dismissed, next, source,
    };
    seen++;
  }
  saveProgress(all);
  if (Array.isArray(d.watched)) write('watched', [...new Set([...read('watched', []), ...d.watched.filter(text)])].slice(-4000));
  changed('all');
  return { films, seen, accounts };
}
