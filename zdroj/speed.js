// Rýchlosť zdrojov: zmeria sa na skúšobnom filme a podľa nej sa vyberajú súbory, ktoré sa nebudú sekať. Podľa ConnectionSpeed.swift.
import * as store from './store.js';
import * as addons from './addons.js';
import * as sources from './sources.js';
import * as builtin from './builtin.js';
import { formatSize, MAX_SIZE } from './rules.js';

// MARK: Aký veľký súbor sa stihne

/** Akčné scény potrebujú viac ako priemer súboru, preto treba rezervu. */
const RESERVE = 1.5, VALID = 30 * 86_400_000;
/** Keď dĺžku nepoznáme: film dve hodiny, časť seriálu trištvrte hodiny. */
const usualLength = isEpisode => isEpisode ? 45 * 60 : 2 * 3600;
const maxSize = (speed, length) => speed / 8 * length / RESERVE;
/** Film by sa z tohto zdroja pravdepodobne sekal. Čo sa nemeralo, to sa neobmedzuje. speeds = { názov addonu: bity za sekundu } */
export const isHeavy = (speeds, size, addon, isEpisode, length = null) => size != null && speeds?.[addon] != null && size > maxSize(speeds[addon], length > 300 ? length : usualLength(isEpisode));

export const isOld = s => Date.now() - s.date > VALID;
/** Meranie, ktoré ešte platí. Iný internet alebo iná Wi-Fi sa tu rozoznať nedajú, preto sa dá aj vymazať. */
export const current = () => { const s = store.speed(); return s && !isOld(s) ? s.sources : null; };

/** „48 Mb/s“, „3,5 Mb/s“ */
export const format = speed => (speed >= 1e7 ? String(Math.round(speed / 1e6)) : (speed / 1e6).toFixed(1).replace('.', ',')) + ' Mb/s';
export function meaning(speed) {
  const size = maxSize(speed, usualLength(false));
  return size >= MAX_SIZE ? 'Stačí na všetky filmy.' : size < 0.7e9 ? 'Na plynulé pozeranie je to málo.' : `Plynulo pôjdu filmy asi do ${formatSize(size)}.`;
}

// MARK: Meranie

const LIMIT = 60_000_000;
/** Rýchlosť zo zaznamenaných kúskov; rozbeh spojenia sa neráta. */
function result(first, warm, total, now) {
  if (first == null || total < 200_000) return null;
  if (warm && now - warm.at >= warm.after) return (total - warm.bytes) * 8000 / (now - warm.at);
  return total * 8000 / Math.max(now - first, 50);
}
/** Stiahne kúsok súboru. Vráti bity za sekundu, null pri zlom súbore a undefined, keď prehliadač k obsahu nepustí. */
async function download(url, seconds, signal) {
  const own = new AbortController(), stop = () => own.abort(), warmUp = Math.min(1000, seconds * 250);
  let timer = setTimeout(stop, 12_000), first = null, warm = null, total = 0, hasAnswer = false;
  signal.addEventListener('abort', stop);
  try {
    const r = await fetch(url, { signal: own.signal, credentials: 'omit', referrerPolicy: 'no-referrer', cache: 'no-store' });
    hasAnswer = true;
    if (!r.ok || r.headers.get('content-type')?.startsWith('text/')) return null;
    for (const reader = r.body.getReader(); total < LIMIT;) {
      const { done, value } = await reader.read();
      if (done) break;
      const now = performance.now();
      if (first == null) { first = now; clearTimeout(timer); timer = setTimeout(stop, seconds * 1000); }
      total += value.length;
      if (!warm && now - first >= warmUp) warm = { at: now, bytes: total, after: warmUp };
    }
    return result(first, warm, total, performance.now());
  } catch {
    if (signal.aborted) return null;
    return hasAnswer ? result(first, warm, total, performance.now()) : own.signal.aborted ? null : undefined;
  } finally { clearTimeout(timer); signal.removeEventListener('abort', stop); own.abort(); }
}
/** Náhradné meranie: ako rýchlo sa plní zásoba prehrávača. Funguje aj tam, kde stránka obsah súboru čítať nesmie. */
function watchPlayer(url, size, seconds, signal) {
  if (!size) return null;
  return new Promise(done => {
    const v = document.createElement('video');
    Object.assign(v, { muted: true, preload: 'auto', playsInline: true });
    v.style.cssText = 'position:fixed;left:0;top:0;width:2px;height:2px;opacity:0;pointer-events:none';
    let from = null, last = null, timer, limit;
    const finish = () => {
      clearInterval(timer); clearTimeout(limit); signal.removeEventListener('abort', finish);
      const speed = from && last.end > from.end ? (last.end - from.end) * size * 8 / v.duration * 1000 / Math.max(last.at - from.at, 250) : null;
      v.removeAttribute('src'); v.load(); v.remove();
      done(signal.aborted ? null : speed);
    };
    const look = () => {
      const b = v.buffered, i = b.length - 1, now = performance.now();
      if (v.seeking || i < 0 || !Number.isFinite(v.duration)) return;
      const end = b.end(i);
      if (!from) from = last = { at: now, end };
      else if (end > last.end) last = { at: now, end };
      // Plná zásoba ďalej nerastie.
      if (now - from.at >= seconds * 1000 || now - last.at > 1500) finish();
    };
    // Začiatok filmu býva čierny a veľa miesta nezaberie, preto kúsok zo stredu.
    v.addEventListener('loadedmetadata', () => { if (v.duration > 60) v.currentTime = v.duration * 0.4; v.play().catch(() => {}); timer = setInterval(look, 100); });
    v.addEventListener('error', finish);
    signal.addEventListener('abort', finish);
    limit = setTimeout(finish, (12 + seconds) * 1000);
    document.body.append(v);
    v.src = url;
  });
}

const TRIAL = { metaId: 'tt0133093', type: 'movie', name: 'The Matrix', videoId: 'tt0133093', year: 1999 };
async function measure(name, found, seconds, signal) {
  // Z malého súboru sa nestihne stiahnuť dosť; zoznam pre prehrávače (m3u8) súborom nie je.
  const files = [...found.items, ...found.unsure, ...found.hiddenSD, ...found.others, ...found.cannot, ...found.copies].filter(s => s.addon === name && (s.size ?? 1e9) > 300e6 && !s.url.includes('.m3u8'));
  if (!files.length) return { name, note: 'Skúšobný film v ňom teraz nie je.' };
  let isBlocked = false, note = null;
  // Jeden súbor môže byť zmazaný alebo na pokazenom serveri.
  for (const f of files.slice(0, 3)) {
    if (signal.aborted) break;
    let url = f.url;
    const owner = builtin.ownerOf(url);
    if (owner) try { url = await owner.linkTo(url); } catch (e) { note = e.sentence ?? null; if (e.isFile) continue; break; }
    let speed = await download(url, seconds, signal);
    if (speed === undefined) { isBlocked = true; speed = await watchPlayer(url, f.size, seconds, signal); }
    if (speed) return { name, speed };
  }
  return { name, note: note ?? (isBlocked ? 'Rýchlosť tohto zdroja sa tu zistiť nedá.' : 'Súbor sa nepodarilo stiahnuť.') };
}
/** Zmeria zdroje po jednom, aby sa navzájom nebrzdili. onChange(čo sa robí, doterajšie výsledky). Zastavené meranie nechá predošlé. */
export async function run(onChange, signal, seconds = 6) {
  const rows = [], list = [...new Set(sources.searched().map(a => a.manifest.name))];
  onChange('Hľadám skúšobný film…', rows);
  const search = sources.searchFor(TRIAL, true);
  await new Promise(done => { signal.addEventListener('abort', done, { once: true }); search.watch(s => s.isDone && done()); });
  for (const name of list) {
    if (signal.aborted) return null;
    onChange(`Meriam ${name}…`, rows);
    rows.push(await measure(name, search.streams, seconds, signal));
  }
  if (signal.aborted) return null;
  const found = rows.filter(r => r.speed);
  if (found.length) store.setSpeed({ date: Date.now(), sources: Object.fromEntries(found.map(r => [r.name, Math.round(r.speed)])) });
  return rows;
}
