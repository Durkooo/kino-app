// Webshare zabudovaný v Kine. Prenesené z Webshare.swift, FileSearch.swift a BuiltInSource.swift.
// Hľadá sa bez prihlásenia, na prehratie treba účet s VIP. Prihlásenie príde z iPhonu ako odtlačok hesla, heslo samo sa sem nedostane.
import { LANG, Q, fold, tokens, classify, detectQuality, plural } from './rules.js';
import { MATCH } from './match.js';
import { within, namesOf } from './addons.js';
import * as store from './store.js';
import * as tmdb from './tmdb.js';

export const ADDON = { url: null, manifest: { id: 'kino.webshare', name: 'Webshare' } };
/** Ten istý súbor vie nájsť aj addon tohto úložiska. */
export const isAddon = name => name.toLowerCase().includes('webshare');
const SCHEME = 'webshare:';
export const owns = url => url.startsWith(SCHEME);
export const isReady = () => !!store.webshare();

/** isAccount = s účtom sa neprehrá nič; isFile = týka sa jediného súboru, ostatné môžu ísť. */
export class Problem extends Error {
  constructor(note, kind = null) { super(note); this.isAccount = kind === 'account'; this.isFile = kind === 'file'; }
  get sentence() { return this.message[0].toUpperCase() + this.message.slice(1) + '.'; }
}
const signedOut = () => new Problem('chýba prihlásenie', 'account'), badLogin = () => new Problem('prihlásenie už neplatí, preneste ho z iPhonu znova', 'account');
const noVIP = () => new Problem('účet nemá VIP, bez neho je sťahovanie na film pomalé', 'account');

// MARK: Spojenie

const pause = ms => new Promise(r => setTimeout(r, ms));
const unescape = s => !s.includes('&') ? s : [['&#39;', "'"], ['&#039;', "'"], ['&apos;', "'"], ['&quot;', '"'], ['&lt;', '<'], ['&gt;', '>'], ['&nbsp;', ' '], ['&amp;', '&']].reduce((t, [a, b]) => t.replaceAll(a, b), s);
/** Jednoduché XML. Číta sa po značkách, aby jeden poškodený znak v názve nezahodil celý zoznam. */
export class Answer {
  constructor(text) { this.text = text; }
  /** Obsah prvej značky s týmto názvom. */
  value(tag) {
    const a = this.text.indexOf(`<${tag}>`), from = a + tag.length + 2, b = a < 0 ? -1 : this.text.indexOf(`</${tag}>`, from);
    return b < 0 ? null : unescape(this.text.slice(from, b)).trim();
  }
  parts(tag) { return this.text.split(`<${tag}>`).slice(1).map(t => new Answer(t.split(`</${tag}>`)[0])); }
}
class Refusal extends Error {
  constructor(code, isBusy) { super('odmietnuté'); this.code = code; this.isBusy = isBusy; }
  problem(otherwise) { return new Problem(this.isBusy ? 'má priveľa otázok, skúste to o chvíľu' : otherwise); }
}
/** Odmietnutie hlási server v odpovedi, nie stavom HTTP. V tele býva odtlačok hesla alebo relácia, preto sa nikde nevypisuje. */
async function ask(name, params) {
  const body = Object.entries(params).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
  for (let attempt = 0; ; attempt++) {
    let text;
    try {
      const r = await fetch(`https://webshare.cz/api/${name}/`, { method: 'POST', body, headers: { 'Content-Type': 'application/x-www-form-urlencoded; charset=UTF-8', Accept: 'text/xml; charset=UTF-8' },
        signal: AbortSignal.timeout(12_000), credentials: 'omit', referrerPolicy: 'no-referrer', cache: 'no-store' });
      if (!r.ok) throw new Problem(`server vrátil chybu ${r.status}`);
      text = await r.text();
    } catch (e) { throw e instanceof Problem ? e : new Problem(e.name === 'TimeoutError' ? 'neodpovedá (vypršal čas)' : 'spojenie zlyhalo'); }
    const a = new Answer(text), status = a.value('status');
    if (status == null) throw new Problem('odpovedi appka nerozumie');
    if (status === 'OK') return a;
    const isBusy = (a.value('error') ?? a.value('message') ?? '').toLowerCase().includes('too many requests');
    if (!isBusy || attempt) throw new Refusal(a.value('code') ?? '', isBusy);
    await pause(1500);
  }
}

// MARK: Účet

/** MD5 prehliadač sám nevie, prihlásenie ho však chce. */
export function md5(text) {
  const b = [...new TextEncoder().encode(text)], bits = b.length * 8, rol = (x, n) => x << n | x >>> 32 - n;
  b.push(128);
  while (b.length % 64 !== 56) b.push(0);
  for (let i = 0; i < 8; i++) b.push(i < 4 ? bits >>> 8 * i & 255 : 0);
  const R = [[7, 12, 17, 22], [5, 9, 14, 20], [4, 11, 16, 23], [6, 10, 15, 21]], h = [0x67452301, 0xefcdab89, 0x98badcfe, 0x10325476];
  for (let o = 0; o < b.length; o += 64) {
    const m = Array.from({ length: 16 }, (_, i) => b[o + 4 * i] | b[o + 4 * i + 1] << 8 | b[o + 4 * i + 2] << 16 | b[o + 4 * i + 3] << 24);
    let [A, B, C, D] = h;
    for (let i = 0; i < 64; i++) {
      const k = i >> 4, [f, g] = [[B & C | ~B & D, i], [D & B | ~D & C, 5 * i + 1], [B ^ C ^ D, 3 * i + 5], [C ^ (B | ~D), 7 * i]][k];
      const sum = A + f + Math.floor(Math.abs(Math.sin(i + 1)) * 2 ** 32) + m[g % 16] | 0;
      [A, D, C, B] = [D, C, B, B + rol(sum, R[k][i % 4]) | 0];
    }
    [A, B, C, D].forEach((x, i) => { h[i] = h[i] + x | 0; });
  }
  return h.flatMap(x => [0, 8, 16, 24].map(s => (x >>> s & 255).toString(16).padStart(2, '0'))).join('');
}

/** Každé prihlásenie je pre server nové zariadenie, preto sa pamätá. Neplatné sa spozná podľa pomalého odkazu. */
const VALID = 60 * 60_000, REFUSED = 5 * 60_000;
let last = null, running = null;
const sameAccount = (a, b) => !!a && !!b && a.login === b.login && a.key === b.key;

async function signIn({ login, key }) {
  let session;
  try {
    session = (await ask('login', { username_or_email: login, password: key, digest: md5(`${login}:Webshare:${key}`), keep_logged_in: '1' })).value('token');
    if (!session) throw new Problem('odpovedi na prihlásenie appka nerozumie');
    const user = await ask('user_data', { wst: session });
    return { session, hasVIP: user.value('vip') !== '0', days: parseInt(user.value('vip_days'), 10) || 0, date: Date.now() };
  } catch (e) {
    if (!(e instanceof Refusal)) throw e;
    throw e.code === 'LOGIN_FATAL_1' ? badLogin() : e.code === 'LOGIN_FATAL_3' ? new Problem('účet je zablokovaný') : e.problem('odmietol prihlásenie');
  }
}
/** isFresh = overiť účet znova, aj keď si ho ešte pamätáme (Nastavenia, zlyhané prehrávanie). */
async function login(isFresh = false) {
  const account = store.webshare();
  if (!account) throw signedOut();
  if (!isFresh && sameAccount(last?.account, account) && Date.now() < last.until) { if (last.problem) throw last.problem; return last.login; }
  if (!sameAccount(running?.account, account)) running = { account, job: signIn(account) };
  const mine = running;
  try {
    const l = await mine.job;
    // Účet bez VIP môže byť o chvíľu predĺžený, preto sa nepamätá.
    last = l.hasVIP ? { account, login: l, until: Date.now() + VALID } : null;
    return l;
  } catch (e) {
    // Odmietnuté heslo sa neskúša stále dookola; po výpadku sa môže hneď znova.
    last = e.isAccount ? { account, problem: e, until: Date.now() + REFUSED } : null;
    throw e;
  } finally { if (running === mine) running = null; }
}
/** Relácia mohla medzitým prestať platiť, napr. po prihlásení na inom zariadení. */
const isOld = l => Date.now() - l.date > 5000;

/** Stav účtu do Nastavení: { ok, text } */
export async function status() {
  try {
    const l = await login(true);
    return l.hasVIP ? { ok: true, text: l.days > 0 ? `VIP ešte ${plural(l.days, 'deň', 'dni', 'dní')}` : 'VIP' } : { ok: false, text: noVIP().sentence };
  } catch (e) { return { ok: false, text: e.sentence ?? 'Webshare neodpovedá.' }; }
}

// MARK: Prehrávanie

/** Náhodné číslo tejto inštalácie, aby server nerátal každé video za ďalšie zariadenie. */
function device() {
  let id = store.read('webshareDevice', null);
  if (!id) { id = crypto.randomUUID(); store.write('webshareDevice', id); }
  return id;
}
const REASONS = { 1: ['súbor už na serveri nie je', 'file'], 3: ['súbor je na heslo', 'file'], 4: ['súbor je teraz nedostupný', 'file'], 5: ['prehráva sa už na priveľa zariadeniach'], 6: ['súbor nie je verejný', 'file'] };
async function link(url, l) {
  try {
    const a = await ask('file_link', { ident: url.slice(SCHEME.length), wst: l.session, download_type: 'video_stream', device_uuid: device(), force_https: '1' }), found = a.value('link');
    if (!/^https?:/.test(found ?? '')) throw new Problem('odkaz na video neposlal');
    return { url: found, isSlow: new URL(found).hostname.startsWith('free.') };
  } catch (e) {
    if (!(e instanceof Refusal)) throw e;
    const [note, kind] = REASONS[/^FILE_LINK_FATAL_(\d)$/.exec(e.code)?.[1]] ?? [];
    throw note ? new Problem(note, kind) : e.problem('odkaz na video neposlal');
  }
}
/** Skutočná adresa videa. Server ju dá až pri prehrávaní a po čase prestane platiť. */
export async function linkTo(url, isFresh = false) {
  const get = async fresh => { const l = await login(fresh); if (!l.hasVIP) throw noVIP(); return [l, await link(url, l)]; };
  let [l, r] = await get(isFresh);
  // Neplatnú reláciu server neohlási, len dá odkaz ako neprihlásenému.
  if (r.isSlow && isOld(l)) [l, r] = await get(true);
  return r.url;
}

// MARK: Hľadanie

/** Medzi videami bývajú aj zvukové stopy a obrazy diskov. */
const UNPLAYABLE = new Set(['mka', 'm4a', 'mp3', 'ac3', 'iso', 'img', 'nrg', 'rar', 'zip', 'srt', 'sub']);
function fileOf(a) {
  const id = a.value('ident'), name = a.value('name'), size = Number(a.value('size'));
  if (!/^[a-z0-9]+$/i.test(id ?? '') || !name || a.value('password') === '1' || UNPLAYABLE.has(/\.([^.]+)$/.exec(name)?.[1].toLowerCase()) || !(size > 0)) return null;
  return { id, name, size };
}
const searchFiles = async query => (await ask('search', { what: query, category: 'video', limit: '120', offset: '0' })).parts('file').map(fileOf).filter(Boolean);

const SPECIAL = { ł: 'l', Ł: 'L', ø: 'o', Ø: 'O', đ: 'd', Đ: 'D', ß: 'ss', æ: 'ae', Æ: 'Ae' };
/** Slová názvu bez diakritiky a apostrofov; „M*A*S*H“ je v názvoch súborov skôr „MASH“. */
function wordsOf(name) {
  const all = tokens([...fold(name.replace(/['’‘´`]/g, ''))].map(c => SPECIAL[c] ?? c).join(''));
  if (all.length >= 3 && all.every(t => /^\p{L}$/u.test(t))) return [[all.join('')], all];
  const words = all.length > 1 && ['the', 'a', 'an'].includes(all[0].toLowerCase()) ? all.slice(1) : all;
  return words.length ? [words] : [];
}
/** „Pan prstenu Dve veze“ a „Pan prstenov Dve veze“ nájdu to isté. */
function isSimilar(x, y) {
  const a = x.join(' ').toLowerCase(), b = y.join(' ').toLowerCase(), row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 0; i < a.length; i++) {
    let before = row[0];
    row[0] = i + 1;
    for (let j = 0; j < b.length; j++) { const v = Math.min(row[j] + 1, row[j + 1] + 1, before + (a[i] === b[j] ? 0 : 1)); before = row[j + 1]; row[j + 1] = v; }
  }
  return row[b.length] * 5 <= Math.max(a.length, b.length);
}
/** Otázky, ktoré spolu nájdu takmer všetko: ku krátkemu názvu treba aj rok, dlhší je presný sám. */
export function queries(names, year, target) {
  const words = [], two = n => String(n).padStart(2, '0');
  for (const w of names.flatMap(wordsOf)) if (!words.some(x => isSimilar(x, w))) words.push(w);
  return words.flatMap(w => {
    const name = w.join(' ');
    if (target.type !== 'movie') return target.season == null || target.episode == null ? [] : [`${name} S${two(target.season)}E${two(target.episode)}`];
    return [...(w.length <= 2 && year ? [`${name} ${year}`] : []), name];
  });
}

const accepts = (f, title) => title.mentions(f.name) && title.judge(f.name, f.size, f.duration ?? null) !== MATCH.other;
/** Každý súbor raz; ten istý býva nahraný viackrát. Poradie podľa najlepšieho miesta v niektorej z odpovedí. */
function merge(answers) {
  const ids = new Set(), sizes = new Set();
  return answers.flatMap((list, n) => list.map((f, i) => [i, n, f])).sort((a, b) => a[0] - b[0] || a[1] - b[1]).map(x => x[2])
    .filter(f => !ids.has(f.id) && ids.add(f.id) && !sizes.has(f.size) && sizes.add(f.size));
}
/** Populárny film máva desiatky kópií. Z každého druhu ich stačí pár, a radšej rôzne veľkých. */
function choose(files, title) {
  const kinds = files.map(f => [classify([f.name], ''), detectQuality([f.name]), title.judge(f.name, f.size)].join()), sizes = {}, chosen = new Set();
  for (const wantsNewSize of [true, false]) files.forEach((f, i) => {
    const taken = sizes[kinds[i]] ??= [];
    if (chosen.has(i) || taken.length >= 8 || wantsNewSize && taken.some(s => Math.abs(s - f.size) < f.size * 0.05)) return;
    taken.push(f.size);
    chosen.add(i);
  });
  return files.filter((_, i) => chosen.has(i));
}

/** Jazyk podľa zvukových stôp videa (ISO 639-2). Neoznačená stopa môže byť česká, vtedy sa nevie. */
export function langOf(tracks) {
  const c = tracks.map(t => t.toUpperCase()), any = (...l) => c.some(x => l.includes(x));
  return any('SLO', 'SLK') ? LANG.sk : any('CZE', 'CES') ? LANG.cz : !c.length || any('', 'UND', 'MUL', 'MIS', 'ZXX') ? null : any('ENG') ? LANG.en : LANG.other;
}
/** 0 = nič tomu nebráni, 1 = nie je isté, 2 = neprehrá sa, null = server formát nepozná. Prehrávač stránky pustí prvú stopu. */
export function riskOf(video, audio) {
  if (!audio.length) return null;
  const bad = audio.map(f => ['DTS', 'TRUEHD', 'MLP'].includes(f.toUpperCase()));
  return bad.every(Boolean) ? 2 : bad[0] || ['MPEG4', 'MPEG2VIDEO', 'MPEG1VIDEO', 'VC1', 'WMV3'].includes(video?.toUpperCase()) ? 1 : 0;
}
/** Údaje zo samotných videí. Nemenia sa, preto stačí spýtať sa raz. */
const details = new Map();
async function load(id) {
  if (details.has(id)) return;
  const a = await ask('file_info', { ident: id }).catch(() => null);
  if (!a) return;
  if (details.size > 1000) details.clear();
  const tracks = a.parts('audio').flatMap(x => x.parts('stream')), length = Number(a.value('length')), size = `${a.value('width')}x${a.value('height')}`;
  const quality = /^\d{3,4}x\d{3,4}$/.test(size) ? detectQuality([size]) : Q.unknown;
  details.set(id, { duration: length > 0 ? length : null, quality: quality === Q.unknown ? null : quality, lang: langOf(tracks.map(t => t.value('language') ?? '')),
                    risk: riskOf(a.parts('video')[0]?.parts('stream')[0]?.value('format'), tracks.map(t => t.value('format') ?? '')) });
}
/** Hľadanie vráti len názov a veľkosť. Server pozná aj skutočný jazyk a formát zvuku, dĺžku a rozlíšenie. Najprv sa pýta na súbory,
 *  pri ktorých to názov neprezradí, a dlho sa na to nečaká. */
async function detailed(files, title) {
  const isUnclear = f => classify([f.name], '') === LANG.unknown || detectQuality([f.name]) === Q.unknown || title.judge(f.name, f.size) === MATCH.unsure;
  const asked = [...files.filter(isUnclear), ...files.filter(f => !isUnclear(f))].slice(0, 24);
  let isLate = false;
  await Promise.race([Promise.all([0, 1, 2, 3, 4, 5].map(async lane => { for (let i = lane; i < asked.length && !isLate; i += 6) await load(asked[i].id); })), pause(4000)]);
  isLate = true;
  return files.map(f => ({ ...f, ...details.get(f.id) })).filter(f => accepts(f, title));
}

/** Zdroje k filmu alebo časti v tvare, aký dávajú addony. info = prísľub s údajmi z TMDB (názvy a rok). */
export async function streams(target, info = Promise.resolve(null)) {
  if (target.type !== 'movie' && (target.season == null || target.episode == null)) return { streams: [], note: 'hľadať sa dajú len filmy a časti seriálov' };
  const account = login().then(l => l.hasVIP ? null : noVIP(), e => e), shown = target.localName ?? target.name;
  const own = namesOf(target.metaId, target.name), names = [...own.titles, target.localName].filter(Boolean), title = within(8, tmdb.matcher(target));
  const find = list => Promise.all(list.map(q => searchFiles(q).catch(() => null)));
  // Na názvy, ktoré už máme, sa pýta hneď. Ostatné doplní TMDB.
  const first = queries(names, target.year ?? own.year, target), early = find(first), known = await within(8, info);
  const more = queries([...names, ...(known?.names ?? [])], target.year ?? own.year ?? known?.year, target).filter(q => !first.includes(q));
  const answers = [...await find(more), ...await early], matcher = await title ?? tmdb.basicMatcher(target, known), failed = answers.includes(null);
  const found = merge(answers.filter(Boolean)).filter(f => accepts(f, matcher)), problem = await account;
  // Účet, s ktorým sa nič neprehrá, nie je výpadok: opakované hľadanie by dopadlo rovnako. Po výpadku sa prihlásenie skúsi pri prehrávaní.
  if (problem?.isAccount) return { streams: [], note: problem.message };
  const list = await detailed(choose(found, matcher), matcher);
  return { failed, note: list.length ? null : failed ? `neodpovedal pri hľadaní „${shown}“` : `„${shown}“ sa nenašlo`,
           streams: list.map(f => ({ url: SCHEME + f.id, behaviorHints: { filename: f.name, videoSize: f.size }, known: { lang: f.lang ?? null, quality: f.quality ?? null, duration: f.duration ?? null, risk: f.risk ?? null } })) };
}
