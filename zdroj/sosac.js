// Sosáč zabudovaný v Kine. Prenesené zo Sosac.swift. Zoznam filmov a seriálov je verejný, videá sú na Streamuj.tv a celé ich pustí len účtu s premium.
// Kino sa ho pýta ako addonu a tituly majú rovnaké ID ako v addone Sosáča, takže história aj Môj zoznam platia pri oboch.
import { fold } from './rules.js';
import { Account, Problem, badLogin } from './account.js';
import * as addons from './addons.js';
import * as store from './store.js';

const PREFIX = 'sosac2_', PAGE = 100, SCHEME = 'sosac:';

// MARK: Zoznamy

/** ID je rovno cesta na serveri. */
const list = (id, name) => ({ type: id.startsWith('movies') ? 'movie' : 'series', id, name: `Sosáč: ${name}` });
const search = kind => ({ type: kind === 'movies' ? 'movie' : 'series', id: `${kind}/simple-search`, extra: [{ name: 'search', isRequired: true }] });
export const ADDON = { url: null, manifest: { id: 'kino.sosac', name: 'Sosáč', resources: ['catalog', 'meta', 'stream'], types: ['movie', 'series'], idPrefixes: [PREFIX], catalogs: [
  search('movies'), search('serials'), list('movies/lists/news-with-dubbing', 'nové s dabingom'), list('movies/lists/news-with-subtitles', 'nové s titulkami'),
  list('movies/lists/news-popular', 'populárne novinky'), list('movies/lists/popular', 'populárne'), list('movies/lists/news-top-rated', 'najlepšie novinky'), list('movies/lists/top-rated', 'najlepšie'),
  list('serials/lists/last-added', 'naposledy pridané'), list('episodes/lists/news-with-dubbing', 'nové časti s dabingom'), list('episodes/lists/news-with-subtitles', 'nové časti s titulkami'),
  list('serials/lists/news-popular', 'populárne novinky'), list('serials/lists/popular', 'populárne'), list('serials/lists/news-top-rated', 'najlepšie novinky'), list('serials/lists/top-rated', 'najlepšie')] } };
/** Pod týmto menom je prihlásenie uložené a tak sa volá aj v prenose z iPhonu. */
export const KEY = 'sosac';
/** Ten istý súbor vie nájsť aj addon Sosáča. */
export const isAddon = name => fold(name).toLowerCase().includes('sosac');
export const isOwnID = id => id.startsWith(PREFIX);

export async function catalogPage(cat, { search: q, skip = 0 } = {}) {
  const all = Object.values(await ask(cat.id, { ...(q ? { q } : {}), pocet: PAGE, stranka: Math.ceil(skip / PAGE) + 1 }) ?? {}), kind = cat.id.split('/')[0];
  const good = all.filter(t => t && Number.isInteger(t._id));
  good.forEach(t => remember(t, kind));
  return { items: good.filter((t, i) => good.findIndex(x => x._id === t._id) === i).map(t => metaOf(t, kind)).filter(Boolean), count: all.length };
}

// MARK: Titul

/** „sosac2_2241:movies“, „sosac2_882:serials“, „sosac2_37496:episodes“; časť v zozname seriálu „sosac2_37496:1:1“ */
function parseID(id) {
  const p = id.startsWith(PREFIX) ? id.slice(PREFIX.length).split(':') : [], kind = p.length === 3 ? 'episodes' : p[1];
  return /^\d+$/.test(p[0] ?? '') && ['movies', 'serials', 'episodes'].includes(kind) ? { number: +p[0], kind } : null;
}
export async function meta(id) {
  const at = parseID(id);
  if (!at) return null;
  const t = await ask(`${at.kind}/${at.number}`);
  if (at.kind === 'serials') {
    const videos = [];
    // Séria číslovaná od nuly príde ako obyčajný zoznam.
    for (const [season, all] of Object.entries(t ?? {})) if (/^\d+$/.test(season)) for (const [episode, e] of Object.entries(all ?? {})) {
      if (!/^\d+$/.test(episode) || !Number.isInteger(e?._id)) continue;
      remember(e, 'episodes');
      videos.push({ id: `${PREFIX}${e._id}:${season}:${episode}`, title: namesOf(e.n)?.main ?? null, season: +season, episode: +episode, released: null, thumbnail: picture(e.i), overview: null });
    }
    const m = t?.info && metaOf(t.info, 'serials', at.number);
    return m && { ...m, videos: videos.sort((a, b) => a.season - b.season || a.episode - b.episode) };
  }
  if (!Number.isInteger(t?._id)) return null;
  remember(t, at.kind);
  const m = metaOf(t, at.kind);
  // V katalógu častí je položkou jedna z nich. Číslo má za názvom, podľa neho ju Kino nájde aj pod IMDb ID.
  return m && at.kind === 'episodes' && Number.isInteger(t.s) && Number.isInteger(t.ep) ? { ...m, name: `${m.name} - ${t.s}x${t.ep}` } : m;
}

/** „default…“ je len náhradný obrázok. */
const picture = url => typeof url === 'string' && /^https?:/.test(url) && !url.includes('/default') ? url.replace(/^http:/, 'https:') : null;
const clean = s => s.trim().replace(/\s+[-–]\s+/g, ': ');
/** `{"cs": ["Kolja"], "us": ["Kolya"]}`, pri seriáloch aj `{"cs": "Ztraceni"}`. Kľúčom je krajina; názov niekedy chýba. */
function namesOf(n) {
  const first = ['cs', 'sk', 'en', 'us', 'uk', 'gb', 'au', 'ca'], keys = [...first, ...Object.keys(n ?? {}).filter(k => !first.includes(k)).sort()];
  const all = keys.flatMap(k => [n?.[k] ?? []].flat().filter(x => typeof x === 'string').map(x => ({ key: k, name: clean(x) }))).filter(x => x.name);
  if (!all.length) return null;
  const rest = all.slice(1).filter(x => addons.plain(x.name) !== addons.plain(all[0].name)), original = rest.find(x => x.key !== 'cs' && x.key !== 'sk')?.name ?? null;
  return { main: all[0].name, original, others: rest.map(x => x.name).filter(x => x !== original) };
}
/** Ten istý zápis ako v addone: „Kolja - (Kolya) - CZ, EN + CZ titulky - (1996)“ */
function metaOf(t, kind, number = t._id) {
  const n = namesOf(t.n), year = parseInt(t.y, 10) || null;
  if (!n) return null;
  const spoken = (Array.isArray(t.d) ? t.d : []).map(d => { const [a, b] = String(d).toUpperCase().split('+'); return a + (b ? ` + ${b.replace('TIT', '')} titulky` : ''); }).join(', ');
  return { id: `${PREFIX}${number}:${kind}`, type: kind === 'movies' ? 'movie' : 'series', name: [n.main, n.original && `(${n.original})`, spoken, year && `(${year})`].filter(Boolean).join(' - '), aliases: n.others,
           poster: picture(t.i), background: picture(t.b), description: t.p || null, releaseInfo: year && String(year), runtime: t.dl > 0 ? `${Math.floor(t.dl / 60)} min` : null,
           genres: Array.isArray(t.g) ? t.g : [], imdbRating: t.m > 0 ? String(t.m) : null, videos: null };
}

// MARK: Zdroje

/** Označenia videí zo zoznamov, aby sa na ne pri hľadaní zdrojov netrebalo pýtať druhýkrát. */
const videos = new Map();
const videoOf = t => /^[a-z0-9]+$/i.test(t?.l ?? '') ? { link: t.l, duration: t.dl > 0 ? t.dl : null } : null;
function remember(t, kind) {
  const v = videoOf(t);
  if (videos.size > 5000) videos.clear();
  if (v) videos.set(`${kind}/${t._id}`, v);
}
/** Jazyky, kvality a titulky filmu alebo časti. Zistia sa aj bez účtu, odkaz na video dá server až pri prehrávaní. */
export async function streamList(id) {
  const at = parseID(id);
  if (!at || at.kind === 'serials') return [];
  const key = `${at.kind}/${at.number}`, v = videos.get(key) ?? videoOf(await ask(key));
  if (!v) return [];
  return (await links(v.link)).variants.map(x => ({
    // Rovnaký popis ako v addone.
    title: `${x.lang} - ${x.quality}` + (x.subtitles.length ? ` - subtitles : ${x.subtitles.map(s => s.lang).join(', ')}` : ''), url: `${SCHEME}${v.link}/${x.lang}/${x.quality}`, subtitles: x.subtitles,
    known: { lang: null, quality: null, duration: v.duration, risk: null } }));
}
/** links = vlastné ID titulu, ktoré už poznáme; info = prísľub s údajmi z TMDB (názvy a rok). */
export async function streams(target, info, links = []) {
  const blocker = account.blocker(), found = await addons.streams(ADDON, target, { links, info }), note = await blocker;
  return note ? { streams: [], note } : found;
}

/** Skutočná adresa videa. Platí pre zariadenie, ktoré si ju vypýtalo, a len nejaký čas. */
export async function linkTo(url, isFresh = false) {
  const l = await account.paid(isFresh), [video, lang, quality] = url.slice(SCHEME.length).split('/');
  let problem = new Problem('video tam teraz nie je', 'file');
  // Streamuj.tv má dve skupiny serverov, z druhej môže video ísť, aj keď z prvej nejde.
  for (const place of [1, 2]) {
    try {
      const found = await links(video, l.session, place);
      if (found.refusal) throw found.refusal;
      const v = found.variants.find(x => x.lang === lang && x.quality === quality);
      // Na tejto adrese je len text s adresou videa.
      const text = v ? (await get(v.url)).trim() : '';
      if (/^https?:\/\/[^\s<]+$/.test(text)) return text;
    } catch (e) { if (e.isAccount) throw e; problem = e; }
  }
  throw problem;
}
export const owns = url => url.startsWith(SCHEME);

// MARK: Účet

/** Film Matrix. Na ňom sa overí, čo účet naozaj prehrá. */
const SAMPLE = '6fcb548442d588f6dd73';
const unpaid = 'účet na Streamuj.tv nemá premium, bez neho pustí len časť filmu';
async function signIn({ login, key }) {
  const session = form({ login, password: key }), user = await player({ action: 'check-user', passwordinmd5: 1 }, session), level = parseInt(user?.result, 10);
  // 0 = účet nepozná, 1 = bez premium, 2 = s premium
  if (Number.isNaN(level)) throw new Problem('odpovedi na prihlásenie appka nerozumie');
  const answer = isPaid => ({ session, isPaid, days: isPaid ? daysLeft(user.expiration) : 0, date: Date.now() });
  if (level >= 2) return answer(true);
  // Táto otázka vraj niekedy odmietne aj dobrý účet. Rozhodne, či s ním server dá celé video.
  const found = await links(SAMPLE, session);
  if (!found.message && found.variants.length) return answer(true);
  if (!level && found.refusal?.message !== unpaid) throw badLogin();
  return answer(false);
}
/** Koľko dní ešte platí premium; 0 = server to neuviedol. Čas v sekundách, „2027-03-01 12:00:00“ alebo „1.3.2027 12:00“. */
export function daysLeft(value, now = Date.now()) {
  let end = Number(value ?? 0);
  if (Number.isNaN(end)) {
    const n = (String(value).match(/\d+/g) ?? []).map(Number), [y, m, d] = n[0] > 31 ? n : [n[2], n[1], n[0]];
    end = n.length >= 3 ? new Date(y, m - 1, d, n[3] ?? 0, n[4] ?? 0).getTime() : 0;
  } else end = end < 1e8 ? 0 : end > 1e12 ? end : end * 1000;
  return end > now ? Math.ceil((end - now) / 86_400_000) : 0;
}
export const account = new Account({ name: 'Sosáč', plan: 'Premium', unpaid, valid: 5 * 60_000, stored: store.sosac, signIn });

// MARK: Spojenie

const form = o => Object.entries(o).map(([k, v]) => `${k}=${encodeURIComponent(v)}`).join('&');
/** V adrese aj v tele môže byť prihlásenie, preto sa nikde nevypisuje a nedostane sa ani do chyby. */
async function get(url, body) {
  try {
    const r = await fetch(url, { ...(body == null ? {} : { method: 'POST', body, headers: { 'Content-Type': 'application/x-www-form-urlencoded' } }), signal: AbortSignal.timeout(12_000), credentials: 'omit', referrerPolicy: 'no-referrer', cache: 'no-store' });
    if (r.status === 404) return 'null';
    if (!r.ok) throw new Problem(`server vrátil chybu ${r.status}`);
    return await r.text();
  } catch (e) { throw e instanceof Problem ? e : new Problem(e.name === 'TimeoutError' ? 'neodpovedá (vypršal čas)' : 'spojenie zlyhalo'); }
}
const json = text => { try { return JSON.parse(text); } catch { throw new Problem('odpovedi appka nerozumie'); } };
/** null = taký titul tam nie je */
const ask = async (path, params = {}) => json(await get(`https://kodi-api.sosac.to/${path}` + (Object.keys(params).length ? '?' + form(params) : '')));
const player = async (params, body, more = '') => json(await get('https://www.streamuj.tv/json_api_player.php?' + form(params) + more, body));

async function links(link, session, place = 1) {
  const q = { action: 'get-video-links', d: 19, link, location: place }, a = read(await player(q, session));
  // Odkaz na celé video má prihlásenie v sebe. Keby ho server z tela požiadavky neprevzal, v adrese ho prijme určite.
  return !session || a.message || a.variants.every(v => v.url.includes('pass=')) ? a : read(await player(q, null, '&' + session));
}
/** Adresa s prihlásením nesmie ísť nezabezpečene ani na cudzí server. */
const secure = url => { try { return /(?:^|\.)streamuj\.tv$/.test(new URL(url).hostname) ? url.replace(/^http:/, 'https:') : null; } catch { return null; } };
/** `{"URL": {"CZ": {"SD": "https://…", "HD": "https://…", "subtitles": {"CZ": "https://…"}}}, "errormessage": null}` */
function read(a) {
  const message = a?.errormessage ? String(a.errormessage) : null, text = fold(message ?? '').toLowerCase(), variants = [];
  for (const [lang, e] of Object.entries(a?.URL ?? {}).sort((x, y) => x[0] < y[0] ? -1 : 1)) {
    if (!e || typeof e !== 'object' || lang.includes('/')) continue;
    const subtitles = Object.entries(e.subtitles ?? {}).map(([l, url]) => ({ lang: l, url: secure(url) })).filter(s => s.url).sort((x, y) => x.lang < y.lang ? -1 : 1);
    for (const quality of ['UHD', 'FHD', 'HD', 'SD']) { const url = secure(e[quality]); if (url) variants.push({ lang, quality, url, subtitles }); }
  }
  // Bez platného premium pošle server odkazy tiež, ale len na časť filmu, a povie to iba touto vetou.
  const refusal = text.includes('neexistuje') && text.includes('jmenem') ? badLogin() : ['cast videa', 'premium', 'vip'].some(x => text.includes(x)) ? new Problem(unpaid, 'account') : null;
  return { variants, message, refusal };
}
